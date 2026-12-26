# Opening a title from another app

Another app can have Everyfin open a film, a series, an episode or anything else that a Jellyfin server has, by one address:

```
everyfin://title/<server>/<title>?play=1
```

- `<server>` is the ID of the server, the `Id` in the answer to `/System/Info/Public`.
- `<title>` is the `Id` of the item on that server. Both IDs work with dashes as well.
- With `play=1` it goes on playing where it was left. A series goes on with its next episode. Without that, its page opens.

Everyfin says so when nobody on the device is signed in to that server, and when the title is gone. Someone with a PIN is asked for it first, and while Everyfin asks who is watching, the title waits up to five minutes for the answer. When whoever is watching is on another server, it asks who wants to go on. So another app never learns whether anything opened, or who is signed in here.

## On Android, Android TV and Fire TV

Any app can open the address, and so can a link in a browser:

```kotlin
startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("everyfin://title/$server/$title?play=1")))
```

`adb shell am start -a android.intent.action.VIEW -d 'everyfin://title/<server>/<title>?play=1'` does the same from a computer.
