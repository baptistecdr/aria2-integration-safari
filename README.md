<h3 align="center">Aria2 Integration</h3>
<p align="center">
     Send downloads, links, and torrent files directly to your Aria2 server or Motrix instance.
    <br>
    <a href="https://github.com/baptistecdr/aria2-integration-safari/issues/new">Report bug</a>
    ·
    <a href="https://github.com/baptistecdr/aria2-integration-safari/issues/new">Request feature</a>
</p>

<div align="center">

![iTunes App Store](https://img.shields.io/itunes/v/6476014369?label=App%20Store)

</div>

## Quick start

- [App Store](https://apps.apple.com/fr/app/aria2-integration/id6476014369)

## How to build

- Install [Node.JS LTS](https://nodejs.org/)
- Clone the project
- Run `npm install`
- Run `npm run build` to build Safari extension
- Open `aria2-integration.xcodeproj` with Xcode
- Modify Signing settings
- Click on Run (macOS or iOS)

## Development

- Run `npm run lint:fix` to lint and fix files
- Run `npm run build:watch` to build and hot-reloads
- Open `aria2-integration.xcodeproj` with Xcode
- Modify Signing settings
- Click on Run (macOS or iOS)

### Internationalization

- The extension speaks English, French, and Chinese. You can add your language
  in [public/_locales](https://github.com/baptistecdr/aria2-integration-safari/tree/main/public/_locales).
  You can find your language
  code [here](https://src.chromium.org/viewvc/chrome/trunk/src/third_party/cld/languages/internal/languages.cc#l23).

## Releases

Run the [Release](.github/workflows/xcode-release.yml) workflow on GitHub and choose `major`, `minor` or `patch`. It sets
the version, tags it, creates the GitHub release, and moves `main` to the next version. The project always has the version
of the next patch release, so `patch` publishes it as is.

Then run the [App Store](.github/workflows/app-store.yml) workflow with that version, once for each step. Each one handles
both iOS and macOS:

1. `preview` shows what would change on the App Store page, and changes nothing.
2. `prepare` waits for the builds, creates the versions, and sends the texts, screenshots and review notes of `AppStore/`,
   then checks that nothing is missing. It doesn't submit the versions.
3. Try the TestFlight builds on the devices.
4. `submit` sends the versions to App Review. Each one goes live as soon as it is approved.

If one platform is already live or in review, `prepare` and `submit` leave it as is and only do the other one.

`AppStore/` is the only copy to edit: what is changed in App Store Connect is replaced by `prepare`. Update
`whats-new.txt` in each language before a release.

The workflow needs an App Store Connect API key with the App Manager role, in three secrets of the repository:
`ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_PRIVATE_KEY` (the content of the `.p8` file). On a Mac signed in with
[`asc`](https://github.com/rorkai/App-Store-Connect-CLI), `scripts/app-store.sh preview x.y.z` does the same.

## Bugs and feature requests

Have a bug or a feature request? Please first search for existing and closed issues. If your problem or idea is not
addressed yet, [please open a new issue](https://github.com/baptistecdr/aria2-integration-safari/issues/new).

## Contributing

- Contributions are welcome!

## Thanks to

- https://github.com/robbielj/chrome-aria2-integration
- https://github.com/rahuliyer95/chrome-aria2-integration
