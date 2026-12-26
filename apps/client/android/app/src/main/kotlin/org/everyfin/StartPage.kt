package org.everyfin

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.ContentProviderOperation
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.tv.TvContract
import android.media.tv.TvContract.WatchNextPrograms
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.Executors

/** The other ones are those of [Titles]. */
private const val JOB = 4

/** How often what was watched elsewhere gets here while nobody opens the app. */
private const val RENEW_EVERY_MS = 2 * 60 * 60_000L

/** How long the program may take for that, from its start until the server has answered. */
private const val RENEW_LIMIT_MS = 60_000L

/** What Dart begins with when it is only for that, in `main_android.dart`. */
private const val WORK = "renewStartPage"

private val PICTURE = Regex("[0-9A-Za-z-]+")

/** Fire OS and Android before 8 may have none. */
fun hasStartPage(app: Context) =
    Build.VERSION.SDK_INT >= 26 && app.packageManager.resolveContentProvider(TvContract.AUTHORITY, 0) != null

/** What Dart wants on the start page, see `StartTitle` there. */
data class StartTitle(
    val id: String,
    val address: String,
    val name: String,
    val isEpisode: Boolean,
    val watchedAt: Long,
    val position: Long,
    val length: Long?,
    val episodeName: String?,
    val season: Int?,
    val episode: Int?,
    val picture: String?,
) {
    companion object {
        fun read(said: Map<String, Any?>) = StartTitle(
            id = said["id"] as String,
            address = said["address"] as String,
            name = said["name"] as String,
            isEpisode = said["isEpisode"] as Boolean,
            watchedAt = (said["watchedAt"] as Number).toLong(),
            position = (said["position"] as Number).toLong(),
            length = (said["length"] as Number?)?.toLong(),
            episodeName = said["episodeName"] as String?,
            season = said["season"] as Int?,
            episode = said["episode"] as Int?,
            picture = said["picture"] as String?,
        )
    }
}

/** What the TV has of ours in its [row]. The [mark] is the hash of what it was made of. Somebody may have [isTakenAway] it there. */
data class StandingTitle(val row: Long, val id: String?, val watchedAt: Long, val mark: Int, val isTakenAway: Boolean)

/** What to do with the rows of the TV, and what to [remember] until the next time: when the titles were watched last, by their ID. */
data class StartPlan(
    val add: List<StartTitle>,
    val change: Map<Long, StartTitle>,
    val remove: List<Long>,
    val remember: Map<String, Long>,
)

/**
 * Leaves alone what is as it was, because the TV draws the rest anew. What this app has [put] there and is gone, somebody has taken
 * away: Google's own page deletes it then, and others may only hide it. That stays away until it was watched again.
 */
fun planStartPage(standing: List<StandingTitle>, put: Map<String, Long>, wanted: List<StartTitle>): StartPlan {
    val (hidden, seen) = standing.partition { it.isTakenAway || it.id == null }
    val rows = seen.associateBy { it.id }
    val takenAway = put.filterKeys { it !in rows } + hidden.mapNotNull { old -> old.id?.let { it to old.watchedAt } }
    val shown = wanted.filter { it.id in rows || (takenAway[it.id] ?: -1) < it.watchedAt }
    val (there, new) = shown.partition { it.id in rows }
    val now = there.associateBy { rows.getValue(it.id) }
    return StartPlan(
        add = new,
        change = now.filter { (row, title) -> row.mark != title.hashCode() }.mapKeys { it.key.row },
        remove = standing.filter { it !in now }.map { it.row },
        remember = takenAway + shown.associate { it.id to it.watchedAt },
    )
}

/**
 * What somebody goes on watching, in the row for that on the start page of a TV, which everybody in the room can read and other apps as
 * well. Dart says what that is and whose. Now and then Android has the program begin without a page, to look for what they have watched
 * elsewhere. There is one per process of a TV.
 */
@RequiresApi(26)
class StartPage private constructor(private val app: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val jobs = app.getSystemService(JobScheduler::class.java)
    private val pictures = findPictures(app)
    private val memory = app.getSharedPreferences("start_page", Context.MODE_PRIVATE)

    /** The page of a TV and the disk, one thing after the other. */
    private val worker = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var isHeard = false

    /** What to do once the page is as it should be, while Android waits for that. */
    private var onRenewed: (() -> Unit)? = null
    private val giveUp = Runnable { finish() }

    fun take(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "client/start_page").apply { setMethodCallHandler(::onDart) }
    }

    /** The program is over. */
    fun leave() {
        channel = null
        isHeard = false
    }

    /** Android wants to know whether something is different by now. Calls [onEnd] once it is. */
    fun renew(onEnd: () -> Unit) {
        onRenewed = onEnd
        main.postDelayed(giveUp, RENEW_LIMIT_MS)
        if (channel == null) {
            Program.beginUnseen(app, WORK)
        }
        askDart()
    }

    fun finish() {
        main.removeCallbacks(giveUp)
        onRenewed?.invoke()
        onRenewed = null
        Program.endUnseen()
    }

    private fun askDart() {
        if (isHeard && onRenewed != null) {
            channel?.invokeMethod("renew", null, object : MethodChannel.Result {
                override fun success(answer: Any?) = finish()

                override fun error(code: String, message: String?, details: Any?) = finish()

                override fun notImplemented() = finish()
            })
        }
    }

    private fun onDart(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "begin" -> {
                isHeard = true
                result.success(null)
                askDart()
            }
            "findMissing" -> result.answer { call.arguments<List<String>>()!!.filterNot { File(pictures, it).exists() } }
            "keepPicture" -> result.answer { keepPicture(call.argument("name")!!, call.argument("bytes")!!) }
            "show" -> {
                val titles = call.arguments<List<Map<String, Any?>>>()!!.map(StartTitle::read)
                result.answer { show(titles) }
            }
            "clear" -> result.answer(::clear)
            else -> result.notImplemented()
        }
    }

    private fun MethodChannel.Result.answer(work: () -> Any?) = worker.execute {
        val done = runCatching(work)
        main.post { done.fold({ success(it.takeIf { it is List<*> }) }) { error("start_page", "$it", null) } }
    }

    /** Under another name first, so that nobody ever sees half of one. */
    private fun keepPicture(name: String, bytes: ByteArray) {
        pictures.mkdirs()
        val part = File(pictures, "$name.part")
        part.writeBytes(bytes)
        part.renameTo(File(pictures, name))
    }

    private fun show(titles: List<StartTitle>) {
        val put = memory.all.mapValues { it.value as Long }
        val (add, change, remove, remember) = planStartPage(findStanding(), put, titles)
        val steps = remove.map { ContentProviderOperation.newDelete(TvContract.buildWatchNextProgramUri(it)).build() } +
            change.map { (row, title) ->
                ContentProviderOperation.newUpdate(TvContract.buildWatchNextProgramUri(row)).withValues(describe(title)).build()
            } +
            add.map { ContentProviderOperation.newInsert(WatchNextPrograms.CONTENT_URI).withValues(describe(it)).build() }
        if (steps.isNotEmpty()) {
            app.contentResolver.applyBatch(TvContract.AUTHORITY, ArrayList(steps))
        }
        memory.edit().clear().apply { remember.forEach(::putLong) }.apply()
        val shown = titles.mapNotNull { it.picture }.toSet()
        pictures.listFiles()?.filter { it.name !in shown }?.forEach(File::delete)
        if (jobs.getPendingJob(JOB) == null) {
            jobs.schedule(
                JobInfo.Builder(JOB, ComponentName(app, StartPageJob::class.java))
                    .setPeriodic(RENEW_EVERY_MS)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build(),
            )
        }
    }

    /** Android gives every app only its own ones. */
    private fun clear() {
        jobs.cancel(JOB)
        app.contentResolver.delete(WatchNextPrograms.CONTENT_URI, null, null)
        pictures.deleteRecursively()
        memory.edit().clear().apply()
    }

    private fun findStanding(): List<StandingTitle> {
        val columns = arrayOf(
            WatchNextPrograms._ID,
            WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID,
            WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS,
            WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_FLAG1,
            WatchNextPrograms.COLUMN_BROWSABLE,
        )
        return app.contentResolver.query(WatchNextPrograms.CONTENT_URI, columns, null, null, null)?.use {
            generateSequence { if (it.moveToNext()) it else null }
                .map { row -> StandingTitle(row.getLong(0), row.getString(1), row.getLong(2), row.getInt(3), row.getInt(4) == 0) }
                .toList()
        }.orEmpty()
    }

    private fun describe(title: StartTitle) = ContentValues().apply {
        val isStarted = title.position > 0
        put(WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID, title.id)
        put(WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_FLAG1, title.hashCode())
        put(WatchNextPrograms.COLUMN_TYPE, if (title.isEpisode) WatchNextPrograms.TYPE_TV_EPISODE else WatchNextPrograms.TYPE_MOVIE)
        put(
            WatchNextPrograms.COLUMN_WATCH_NEXT_TYPE,
            if (isStarted) WatchNextPrograms.WATCH_NEXT_TYPE_CONTINUE else WatchNextPrograms.WATCH_NEXT_TYPE_NEXT,
        )
        put(WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS, title.watchedAt)
        put(WatchNextPrograms.COLUMN_TITLE, title.name)
        put(WatchNextPrograms.COLUMN_EPISODE_TITLE, title.episodeName)
        put(WatchNextPrograms.COLUMN_SEASON_DISPLAY_NUMBER, title.season?.toString())
        put(WatchNextPrograms.COLUMN_EPISODE_DISPLAY_NUMBER, title.episode?.toString())
        put(WatchNextPrograms.COLUMN_LAST_PLAYBACK_POSITION_MILLIS, title.position)
        put(WatchNextPrograms.COLUMN_DURATION_MILLIS, title.length)
        put(WatchNextPrograms.COLUMN_POSTER_ART_ASPECT_RATIO, WatchNextPrograms.ASPECT_RATIO_16_9)
        put(WatchNextPrograms.COLUMN_POSTER_ART_URI, title.picture?.let { "${findPicture(it)}" })
        put(WatchNextPrograms.COLUMN_INTENT_URI, open(title).toUri(Intent.URI_INTENT_SCHEME))
    }

    /** By our own name, so that no other app can answer to the address. */
    private fun open(title: StartTitle) = Intent(Intent.ACTION_VIEW, Uri.parse(title.address)).setClass(app, MainActivity::class.java)

    private fun findPicture(name: String): Uri =
        Uri.Builder().scheme("content").authority("${app.packageName}.start_page").appendPath(name).build()

    companion object {
        private var now: StartPage? = null

        fun of(context: Context) = now ?: StartPage(context.applicationContext).also { now = it }

        fun findPictures(app: Context) = File(app.noBackupFilesDir, "start_page")
    }
}

/** Has the program look what there is by now. */
@RequiresApi(26)
class StartPageJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        StartPage.of(this).renew { jobFinished(params, false) }
        return true
    }

    /** The network is gone, or Android wants the room for others. The next time is soon enough. */
    override fun onStopJob(params: JobParameters): Boolean {
        StartPage.of(this).finish()
        return false
    }
}

/** The pictures of the titles there, for whoever shows them. Those, and nothing else, may be seen by every app. */
class StartPictures : OnlyPictures() {
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val name = uri.pathSegments.singleOrNull()
        if (mode != "r" || name == null || !PICTURE.matches(name)) {
            throw FileNotFoundException("No such picture")
        }

        return ParcelFileDescriptor.open(File(StartPage.findPictures(context!!), name), ParcelFileDescriptor.MODE_READ_ONLY)
    }
}
