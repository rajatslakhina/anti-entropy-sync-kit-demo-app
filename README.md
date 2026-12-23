# AntiEntropySync Demo

**An iPhone keeps a 4,000-chunk retrieval corpus in step with a server by comparing Merkle hashes. When the server re-embeds one article, the phone fetches 13 chunks and deletes 2, in 6 requests and 21.2 KB instead of a 2.3 MB re-download, and it refuses a chunk that a bad cache altered.**

This is the runnable companion to [AntiEntropySync](https://github.com/rajatslakhina/anti-entropy-sync-kit), a Swift package for anti-entropy sync of an on-device replica. The app depends on the package by its GitHub URL, pinned to exactly one release (`exactVersion` 1.0.1, with the resolved version committed in `Package.resolved`), never a local path or a branch. The pin is exact because the app also uses the package's `AntiEntropySyncUI` demo product, which is outside its semantic-versioning promise.

<p align="center">
  <img src="Demo/Screenshots/reembed.png" width="300" alt="Re-embed scenario: server and replica roots match; 14 blue subtrees were repaired; the last pass converged in 6 requests, fetched 13 of 4,001 records, 21.2 KB against a 2.3 MB full re-download.">
</p>

## Why this matters

An app that searches or answers questions on the device needs a local copy of its knowledge base and the embeddings that go with it. That copy goes stale every time the server edits, deletes or re-embeds a chunk. Downloading it all again costs the whole corpus. A server-side change log with a cursor per device costs the server a log and tombstones it keeps until it compacts them, after which a device that was offline has to start again from nothing. Anti-entropy costs neither: the phone and the server compare a tree of hashes from the top down and exchange only what differs. Every answer is checked against one trusted root hash, so the hashes and payloads can come from a CDN without being trusted for integrity. (A CDN can still read them; the library's README covers confidentiality.)

## What you see

The grid shows the 256 subtrees one level above the buckets. Orange subtrees differ from the server; blue ones differed when the server last changed and match now (so after several passes, blue counts everything those passes repaired). Below it, the last pass's cost sits next to what a full re-download would cost.

Each scenario starts from a fresh server with the synthetic corpus (400 articles × 10 chunks; generated text and random bytes standing in for embedding vectors, not a real model's output). The replica first syncs from empty, then the server makes one change: article 42 re-embedded with `embed-v2` (10 chunks), chunks 3 and 4 of article 7 deleted, 3 new chunks added to article 7.

| Scenario (`-scenario`) | What happens |
|---|---|
| `reembed` (default) | The second pass converges: 6 requests, 13 fetched, 2 deleted, 21.2 KB. |
| `tamper` | A bad cache flips one byte in a payload. The pass stops with an integrity failure, and nothing from that batch is applied. The deletes (from listings already verified against the root) were applied, so the replica holds 3,998 records and one subtree shows blue. Until a pass converges, the replica mixes two snapshots, which is why an app should query it only after `.converged`. Tap **Sync** and a clean pass converges. |
| `churn` | The server takes another write (article 99, chunk 0) while the pass is walking the tree. The pinned snapshot expires, and the pass starts over once and converges on the new snapshot: 8 requests including the one that failed, 14 fetched, 1 restart. The mid-pass write's subtree is shown grey (in sync), not blue: it differed only after the grid was drawn, and the same pass fetched it. |
| `budget` | With a budget of 5 records per pass, the change takes several passes: `partial, 8 left`, then `partial, 3 left`. Tap **Sync** to finish (the button uses the app's normal budget). |
| `firstSync` | Only the first sync: 4,000 records, 73 requests. On an empty replica the walk is overhead, 2.6 MB against 2.3 MB of payloads. That trade-off is in the library's README. |

**Change server** applies another revision of the change without syncing, so you can watch subtrees turn orange and then blue on **Sync**.

| Tampered payload | Snapshot expires mid-pass | Budget of 5 per pass |
|---|---|---|
| <img src="Demo/Screenshots/tamper.png" width="230" alt="Tamper scenario: roots differ; 13 subtrees orange and 1 blue (the 2 deletes, applied before the refused batch); the replica holds 3,998 records; the last pass was refused because the payload for kb/article-0007#chunk-10 does not match its digest."> | <img src="Demo/Screenshots/churn.png" width="230" alt="Churn scenario: roots match; the last pass converged in 8 requests after 1 restart, fetching 14 records and deleting 2."> | <img src="Demo/Screenshots/budget.png" width="230" alt="Budget scenario: roots differ; 3 subtrees orange and 11 blue; the last pass is partial with 3 records left after 6 requests and 5 fetched."> |

## How to run it

1. `git clone https://github.com/rajatslakhina/anti-entropy-sync-kit-demo-app.git`
2. Open `Demo.xcodeproj` in Xcode 16.4 or later (CI builds it with 16.4). Xcode resolves AntiEntropySync from GitHub.
3. Select the **Demo** scheme and an iPhone Simulator running iOS 17 or later (the app is iPhone-only; it has been run on iOS 27.3), then Build & Run.
4. To start a different scenario, add `-scenario tamper` (or `churn`, `budget`, `firstSync`) under Product › Scheme › Edit Scheme › Run › Arguments, or pick one from the **Scenarios** menu at the bottom of the screen. The menu, **Sync** and **Change server** call the same model methods (`run`, `sync`, `changeServer`) that the launch arguments trigger; the verification script below exercised those methods through launch arguments, not by tapping.

5. To reproduce the verification below (bash on macOS; it creates and deletes its own simulator, needs the iOS 27.3 runtime and the iPhone 17 Pro device type unless you set `RUNTIME` and `DEVICE_TYPE` (see the script header), and deletes and recreates `build/`): `mkdir -p /tmp/ae-run && bash -c 'scripts/run-sim.sh . /tmp/ae-run 2>&1 | tee /tmp/ae-run/log.txt; echo "exit code: ${PIPESTATUS[0]}" | tee -a /tmp/ae-run/log.txt'`.

`Demo/DemoApp.swift` owns the configuration: the tree shape the server and replica share, the request and per-pass limits, and the sample corpus. The console view and the fault-injecting source come from the package's `AntiEntropySyncUI` product.

## Verification

- CI on every push to `main` selects Xcode 16, resolves the package from GitHub at the exact release recorded in the committed `Package.resolved` (and fails rather than rewrite it), and builds the app for `generic/platform=iOS Simulator` (see the [Actions tab](https://github.com/rajatslakhina/anti-entropy-sync-kit-demo-app/actions)). CI only compiles the app; it does not launch it.
- The app was run on an iOS 27.3 Simulator (iPhone 17 Pro, created for the run and deleted afterwards) with AntiEntropySync 1.0.1 resolved from GitHub (`Package.resolved`: revision `691b26f`, which the v1.0.1 tag points at; the script checks both). `scripts/run-sim.sh` built commit `464c677` with the committed pin locked, launched each of the five scenarios, then four follow-ups that call the same model methods as the buttons (`tamper` then Sync, `budget` then Sync, Change server, Change server then Sync), waited for each finished marker, checked the process was still running (all nine were) and took a screenshot. The four in `Demo/Screenshots/` are byte-identical to that run's captures. The tagged commit differs from `464c677` only in this README. The release notes quote the pass log.
- It has not been run on a physical device.

## License

MIT
