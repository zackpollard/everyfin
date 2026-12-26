package org.everyfin

import org.junit.Assert.assertEquals
import org.junit.Test

class StartPageTest {
    private fun title(id: String, watchedAt: Long = 100, position: Long = 0) = StartTitle(
        id = id,
        address = "everyfin://title/s1/$id?play=1",
        name = "The harbour",
        isEpisode = false,
        watchedAt = watchedAt,
        position = position,
        length = 6_000_000,
        episodeName = null,
        season = null,
        episode = null,
        picture = "$id-Backdrop-t1",
    )

    private fun standing(row: Long, title: StartTitle, isTakenAway: Boolean = false) =
        StandingTitle(row, title.id, title.watchedAt, title.hashCode(), isTakenAway)

    @Test
    fun `an empty page gets all of them`() {
        val wanted = listOf(title("m1"), title("m2", watchedAt = 90))

        val plan = planStartPage(emptyList(), emptyMap(), wanted)

        assertEquals(StartPlan(wanted, emptyMap(), emptyList(), mapOf("m1" to 100, "m2" to 90)), plan)
    }

    @Test
    fun `only what is different changes, and what is over goes`() {
        val further = title("m2", watchedAt = 200, position = 60_000)
        val standing = listOf(standing(1, title("m1")), standing(2, title("m2")), standing(3, title("m3")))
        val put = mapOf("m1" to 100L, "m2" to 100L, "m3" to 100L)

        val plan = planStartPage(standing, put, listOf(further, title("m1")))

        assertEquals(StartPlan(emptyList(), mapOf(2L to further), listOf(3L), mapOf("m1" to 100, "m2" to 200)), plan)
    }

    @Test
    fun `what somebody has taken away stays away, also while others are in front of it`() {
        val put = mapOf("m1" to 100L)
        val nothing = StartPlan(emptyList(), emptyMap(), emptyList(), put)

        assertEquals(nothing, planStartPage(emptyList(), put, listOf(title("m1", position = 60_000))))
        assertEquals(nothing, planStartPage(emptyList(), put, emptyList()))
    }

    @Test
    fun `a page that only hides it has it no longer after that`() {
        val standing = listOf(standing(1, title("m1"), isTakenAway = true))

        val plan = planStartPage(standing, mapOf("m1" to 100L), listOf(title("m1")))

        assertEquals(StartPlan(emptyList(), emptyMap(), listOf(1L), mapOf("m1" to 100)), plan)
    }

    @Test
    fun `so does what was watched at no known time, which stands there until then`() {
        val undated = title("m1", watchedAt = 0)

        assertEquals(listOf(undated), planStartPage(emptyList(), emptyMap(), listOf(undated)).add)
        assertEquals(emptyList<StartTitle>(), planStartPage(emptyList(), mapOf("m1" to 0L), listOf(undated)).add)
    }

    @Test
    fun `it comes back once it was watched again`() {
        val again = title("m1", watchedAt = 200)

        val plan = planStartPage(emptyList(), mapOf("m1" to 100L), listOf(again))

        assertEquals(StartPlan(listOf(again), emptyMap(), emptyList(), mapOf("m1" to 200)), plan)
    }

    @Test
    fun `none stands there twice`() {
        val standing = listOf(standing(1, title("m1")), standing(2, title("m1")))

        assertEquals(listOf(1L), planStartPage(standing, mapOf("m1" to 100L), listOf(title("m1"))).remove)
    }
}
