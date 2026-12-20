# Edge for Mac (SwiftUI)

Runs on macOS 15 or later (the bundled engine needs it), Apple silicon.

A native client for the Edge service, styled after the "warm and squircle" redesign.

Build with `./build.sh`, then `./package.sh` for the disk image (Command Line Tools are enough). The build
needs `bun install` done in the repo for the fonts, and an existing Edge app to take the service and
inference engine from (`EDGE_RESOURCES`, by default the installed app's `Contents/Resources`). The version
is in `VERSION`.

The wire types are written by hand against protocol revision 28 (`Service.swift`, `Types.swift`);
the app refuses a service speaking another revision.

## Only in this app

Web search: with the globe on, the message's first 400 characters go to Tavily with your own API key
(kept in `~/Library/Application Support/Edge Swift`, readable only by you), and the results are attached to the message as a text file the model reads.

## Not matched with the Electron app

- Automatic updates and release switching, installing the command line tool, and update or
  login-item commands from other clients: these belong to the Electron app that ships Edge.
- Drafter choice (always automatic), hiding and unhiding found models, and per-device memory limits.
- Fact check uses Exa only; Tavily returns results, not verdicts.
