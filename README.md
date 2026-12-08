# Dish Sky Finder for iPhone

A native SwiftUI app. Needs a Mac with Xcode 15 or later, and an iPhone on iOS 17 or later. Your Xcode must be new enough to support the iOS version on the phone.

## Install on your iPhone

1. Open `DishSkyFinder.xcodeproj`.
2. In Xcode's settings, open Accounts and sign in with your Apple Account.
3. Select the DishSkyFinder project, then the DishSkyFinder target, then Signing & Capabilities. Choose your team. If Xcode says the bundle identifier is taken, change it to something of your own.
4. Plug in the iPhone, unlock it and trust the computer. Choose it at the top of the Xcode window.
5. Press Run (Command-R).
6. If Xcode says Developer Mode is off, turn it on in the iPhone's Settings, under Privacy & Security. The phone restarts. Run again.
7. If the phone says the developer isn't trusted, go to Settings, General, VPN & Device Management and trust your account.

With a free account the app stops opening after 7 days. Run it from Xcode again to renew it. Don't delete the app first, because that erases your satellites and notes.

The simulator has no compass or camera, so test aiming on a real phone.

## Where things are

- `Core`: aiming math, orbits, passes, magnetic north, satellite list and backups
- `SGP4`: David Vallado's SGP4 orbit code from the python-sgp4 project (MIT license included), with a small C bridge
- `Device`: compass, location, camera, sound and vibration
- `Views`: the screens
- `Resources`: built-in satellites, World Magnetic Model 2025 and Natural Earth coastlines
