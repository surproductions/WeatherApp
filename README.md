# Little Weather

Watch the weather instead of reading it. Every place is a small floating 3D world where the forecast plays out: rain, settling snow, fog, wind, lightning and daylight.

- **Today**: drag the sun along the day, or press *Play day*. Drag the scene to turn it.
- **Week**: pick a day to see its weather, temperature range, and rain or snow total.
- **Places**: search for any city. The app picks matching scenery (city, mountains, coast or desert); the mountain button on *Today* changes it.

Phones show one view at a time; wide screens show all three.

## Run it

```sh
npm install
npm run dev      # development server
npm run build    # static site in dist/, can be hosted from any folder
npm test
```

Forecasts and place search come from [Open-Meteo](https://open-meteo.com) and need no API key (its free tier is for non-commercial use). If it can't be reached, the app keeps the last forecast and says how old it is, or shows a sample forecast and says so if it has none yet.

## How it fits together

| File | What it does |
| --- | --- |
| `src/weather.js` | Fetches and parses forecasts, writes the sentences, works out sun position and sky colours |
| `src/stage.js` | One WebGL renderer shared by all views; lighting, clouds, rain, snow |
| `src/scenes/` | The four scenes, modelled in code with `kit.js` (no 3D files) |
| `src/main.js` | App state and interface |

## iPhone app

`ios/` is a native SwiftUI and SceneKit app for iOS 18 or later. It shares no code with the web version, only the models: `npm run export-models` turns the scenes in `src/scenes/` into the `.diorama` files it loads.

- **With a Mac:** open `ios/LittleWeather.xcodeproj` in Xcode, choose your team under *Signing & Capabilities*, and run.
- **Without one:** `.github/workflows/ios.yml` attaches an **unsigned** `LittleWeather.ipa` to the `ios-latest` release. Sign it with your own Apple ID, for example with Sideloadly or AltStore, to install it.
