# Rate 2027

An iPhone app for rating every day of 2027 from 1 to 10. Built with SwiftUI and Swift Charts, with no third-party code. Ratings are stored only on the phone.

- **Today**: rate the day, tag what shaped it, add a note, and catch up on missed days. Future days are locked.
- **Year**: the whole year as a colour grid, or month by month. Tap a day to edit it.
- **Stats**: averages, trend, distribution, months, weekdays, tags, streaks, and best and toughest days.
- **Settings**: reminders that skip days you've rated, tags, CSV export, backup and restore.

## Put it on your iPhone

You need a Mac with Xcode 16 or later, and an iPhone on iOS 17 or later.

1. Open `Rate2027.xcodeproj`.
2. Select the **Rate2027** target, then **Signing & Capabilities**. Choose your team (a free Apple ID works) and change the bundle identifier from `com.example.rate2027` to something of your own.
3. Connect your iPhone, select it at the top of the window and press **Run** (⌘R).

With a free Apple ID the app stops opening after 7 days. Run it from Xcode again to renew it; your ratings are kept as long as you don't delete the app or change the bundle identifier. A paid developer account extends this to a year.

## Development

- `⌘U` runs the tests in `Rate2027Tests`.
- To see the app with made-up data, turn on the `-demo -today 2027-09-18` launch argument in the scheme. Demo data is never saved.
- The GitHub workflow builds the app, runs the tests and uploads screenshots.
