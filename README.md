<p align="center">
  <img src=".github/assets/logo.svg" width="112" alt="Respite">
</p>

<h1 align="center">Respite</h1>

<p align="center">
  <b>Focus deeply. Rest gently.</b><br>
  A calm focus timer for your Mac menu bar, with gentle full-screen breaks<br>and posture &amp; blink reminders.
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/break-dark.gif">
    <img src=".github/assets/break-light.gif" width="720" alt="Your desktop melts into a Respite break, then comes back">
  </picture>
</p>

## Breaks that respect your flow

A heads-up a minute before each break, one-click snoozes, and a small countdown next to your pointer for the last few seconds. Your focus timer lives in the menu bar.

<table>
  <tr>
    <td align="center" width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/menubar-dark.png">
        <img src=".github/assets/menubar-light.png" width="300" alt="Menu bar panel">
      </picture>
      <br><sub>Menu bar panel</sub>
    </td>
    <td align="center" width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/heads-up-dark.png">
        <img src=".github/assets/heads-up-light.png" width="400" alt="Heads-up before a break">
      </picture>
      <br><sub>Heads-up before a break</sub>
    </td>
  </tr>
</table>

## Breaks that feel good

Your desktop melts into a blur, or rest under a slow animated scene. Longer breaks add a breathing guide: 4 seconds in, 6 out.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/break-screen-dark.jpg">
  <img src=".github/assets/break-screen-light.jpg" alt="A long break with the Silk background and breathing guide">
</picture>

## Rest under your own sky

Four GPU-drawn scenes, calm and slow, each tinted with your app colour, in light or dark.

<table>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/scene-aurora-dark.gif">
        <img src=".github/assets/scene-aurora-light.gif" width="200" alt="Aurora">
      </picture>
      <br><b>Aurora</b>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/scene-silk-dark.gif">
        <img src=".github/assets/scene-silk-light.gif" width="200" alt="Silk">
      </picture>
      <br><b>Silk</b>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/scene-water-dark.gif">
        <img src=".github/assets/scene-water-light.gif" width="200" alt="Water">
      </picture>
      <br><b>Water</b>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset=".github/assets/scene-drift-dark.gif">
        <img src=".github/assets/scene-drift-light.gif" width="200" alt="Drift">
      </picture>
      <br><b>Drift</b>
    </td>
  </tr>
</table>

## Posture &amp; blink

Small reminders that float by for a few seconds and never block a click.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/reminders-dark.png">
    <img src=".github/assets/reminders-light.png" width="480" alt="Posture and blink reminders">
  </picture>
</p>

## Make it yours

Pomodoro, Eye Care, Deep Focus or your own rhythm. Pick an app colour, light or dark (or follow the system), how strict breaks are, and where reminders appear.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/settings-dark.png">
  <img src=".github/assets/settings-light.png" alt="Respite settings">
</picture>

<details>
<summary><b>First launch</b></summary>
<br>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/onboarding-dark.png">
  <img src=".github/assets/onboarding-light.png" alt="Respite welcome screen">
</picture>
</details>

## Features

- **Focus timer in the menu bar**, with long breaks every few sessions and an optional "wait for me after each break".
- **Full-screen breaks** on every display: blurred desktop or an animated scene, plus a breathing guide on longer breaks.
- **Heads-up, snooze and pointer countdown**, so a break never takes you by surprise.
- **Posture & blink reminders**: pick how often, how big, and where.
- **Skip rules** from casual to hardcore, and snooze limits.
- **Pauses when you're away**: time away counts as a break.
- **Your colour, your theme**: light, dark or system, in the app, the breaks and the scenes.

## Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later to build

## Build

```sh
scripts/build.sh              # Debug build into build/
scripts/build.sh debug --run  # build and (re)launch
scripts/build.sh release      # Release build
scripts/build.sh test         # unit tests
```

## Release

```sh
scripts/release.sh 0.2.0      # or 0.2.0-beta.1; add --skip-tests to skip the tests
```

This runs the tests, builds Release with that version, signs it and writes `dist/0.2.0/` (git-ignored):
`Respite-0.2.0.dmg`, `Respite-0.2.0.zip`, `SHA256SUMS.txt` and a `RELEASE_NOTES.md` to edit. It prints the
`git tag` / `gh release create` commands to publish them. It signs with a Developer ID certificate when one is
in the keychain (`SIGN_IDENTITY` to choose, `NOTARY_PROFILE` to also notarize), ad-hoc otherwise.

## Control it from anywhere

Respite answers `respite://` URLs, so Shortcuts, Raycast or Terminal can drive it:

```sh
open respite://start-break
open respite://skip-break
open "respite://pause?minutes=30"
open respite://resume
open respite://toggle-pause
open respite://restart
open respite://settings
```

## Privacy

Everything stays on your Mac. Screen Recording is optional and only used for the "Blurred desktop" break background: one still image per display at the start of a break, never saved or sent. Activity is written to a plain log at `~/Library/Logs/Respite/events.log`.

## Website

`site/` holds a one-page landing page (plain HTML, no build step, light and dark themes). Open `site/index.html` to view it, or serve the folder with GitHub Pages or any static host.

## Acknowledgements

- **[LookAway](https://lookaway.com)**: the main inspiration for Respite: its gentle breaks, heads-up reminders and calm feel.
- **Craft Anything**: the main tool used to study, plan and build Respite.
- **[TomatoBar](https://github.com/ivoronin/TomatoBar)** (MIT): inspired the menu bar popover, event log, URL commands and "wait after break".
