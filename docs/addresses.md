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

## On iPhones, iPads, the Mac and the Apple TV

It is an address as any other. iOS asks whoever pressed a link to it in a browser first.

```swift
UIApplication.shared.open(URL(string: "everyfin://title/\(server)/\(title)?play=1")!)
```

In a terminal on a Mac: `open 'everyfin://title/<server>/<title>?play=1'`.

## On Linux and Windows

The desktop knows the address once the app is installed. On Linux the desktop file says so, which an AppImage only brings to the desktop with a program such as AppImageLauncher. On Windows the installer does it, and the portable version does not.

- Linux: `xdg-open 'everyfin://title/<server>/<title>?play=1'`
- Windows: `start "" "everyfin://title/<server>/<title>?play=1"`

Both also take it as their one argument: `everyfin 'everyfin://…'`. Where the app runs already, that one opens it.

## On TVs of Samsung

There an app starts another one by its ID, and hands it data under a name. As on Samsung's own start page the name is `PAYLOAD`, and the address stands in it as `values`:

```js
var payload = JSON.stringify({ values: 'everyfin://title/' + server + '/' + title + '?play=1' });
var data = new tizen.ApplicationControlData('PAYLOAD', [payload]);
var wish = new tizen.ApplicationControl('http://tizen.org/appcontrol/operation/default', null, null, null, [data]);
tizen.application.launchAppControl(wish, 'org.everyfin');
```

This needs the privilege `http://tizen.org/privilege/application.launch`.

## On TVs of LG

There it is a parameter with the name that LG has for it, `contentTarget`:

```js
webOS.service.request('luna://com.webos.applicationManager', {
  method: 'launch',
  parameters: { id: 'org.everyfin', params: { contentTarget: 'everyfin://title/' + server + '/' + title + '?play=1' } },
});
```

From a computer: `ares-launch org.everyfin -p '{"contentTarget": "everyfin://title/<server>/<title>?play=1"}'`.
