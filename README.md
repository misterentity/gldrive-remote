# GlDrive Remote

Native SwiftUI companion for GlDrive on Windows. The app targets iOS 27 and uses the desktop light theme, live command deck and private device pairing. The sample dashboard is available from Explore with sample data. It is separate from the connected screens.

## Choose a build

Download the [source package](https://github.com/misterentity/gldrive-remote/releases/latest) that matches your devices. **Build 24** includes the iPhone app and widget. **Build 25** also embeds the read-only Watch app and needs a watchOS profile. Both include the same startup animation and remote controls. Sign the targets yourself in Xcode.

Build 27 adapts to the available window on iPhone Duo. The front screen uses system tabs below the clock when iOS reserves one side of the display. A wider window pairs dashboard panels and fits more cards across each row. At 760 points or wider, a sidebar includes Search, Wishlist and Storage when the PC offers those tools. On the inner display, larger text keeps the bottom tabs. Rotating or resizing the window keeps the active navigation stack.

Build 31 no longer asks you to pair again when iOS started the app while the iPhone was locked. Build 30 shows the app’s build number under **This iPhone**. Build 29 added a test button for closed-app alerts and opened Approvals when you tap an approval alert. Build 28 added editable settings forms, site and rule editors, settings history, Plex sharing, library imports, change simulation, and IRC topics and members. Notifications can include approval requests, alerts and problems while the app is connected. For alerts when it is closed, set up [ntfy](https://ntfy.sh) under **This iPhone → Alerts when GlDrive is closed**; the PC sends those, and the ntfy server can read them. The app also supports Light, Dark and iPad layouts.

## Start here

1. Install [GlDrive for Windows v3.20.55 or later](https://github.com/misterentity/GlDrive/releases/latest). Exit any previous version when transfers are idle. The installer offers optional Tailscale setup.
2. In Settings → Remote, enable private connections. Tailscale addresses are selected automatically. For a phone on the same home network, select Also allow this LAN and choose the PC’s private IP. Custom VPN entries take one local address and a private source CIDR per line. Apply remote settings separately from the rest of Settings. Windows may ask to update the scoped firewall rules. Check the bound addresses displayed on the panel. The default port is 8757.
3. On the Mac, open GlDriveRemote.xcodeproj in Xcode 27. Select your signing team, a unique bundle identifier if required, and an iPhone running iOS 27 with a passcode. Build and run. An unsigned device archive cannot be installed as-is. No package manager, cloud service or app account is required.
4. Select Pair a device in the Windows Remote panel. Full access is the default. Choose limited access first if you want to restrict that device to viewing and operating. Name the phone and scan the QR inside GlDrive Remote or paste the link. The offer is valid for ten minutes and is single-use. The computer and phone must be able to communicate over an offered network.
5. Use More to search the permitted tool catalog. Use More → Settings → Browse desktop settings for a revision-checked change with a runtime preview. Use This iPhone to change the app lock timeout, reconnect or unpair. For an offline or lost phone, revoke it on the PC.

## Startup animation

Tap GLDRIVE to replay the ASCII eye. In **This iPhone → Startup**, choose **Launch & unlock**, **Every open** or **Off**. Automatic playback waits for device authentication. Reduce Motion and deep links skip automatic playback.

## Scanning the pairing code

Tap **Scan pairing code** and allow Camera access. Keep the entire QR code in view. When GlDrive returns to the pairing screen, review the access level and tap **Pair with PC**. Scanning does not grant access by itself.

If the preview cannot start, tap **Try again**. If access was denied, use **Open Settings** to turn on Camera for GlDrive Remote. You can also use the iPhone Camera app to scan the QR code and open its GlDrive link, or paste the one-time link into the pairing screen. Keep the link private. If the code expires, generate a new one on Windows.

## Companion features

### Apple Watch

Build 25 includes the GlDriveWatch target. The Watch shows transfer failures and low-space warnings while open.

1. In Xcode, sign into the same account and select the same team on all three targets. Pair the watch with the development iPhone and make it available to Xcode for signing. Build GlDriveRemote for that phone, then install GlDrive on the watch from the Watch app on iPhone if needed.
2. Open **This iPhone** in GlDrive Remote. Connect to GlDrive v3.20.55 or later. Turn on **CarPlay & Siri** for read-only dashboard access, then **Share with Apple Watch**. Tap **Sync watch**.
3. On the watch, launch GlDrive and scroll with the Digital Crown for download progress, queued work, FXP races, remaining files, free space, completion and failure counts. Tap **Refresh** to ask the paired iPhone for an update. The watch has no direct PC connection.
4. An orange clock indicates old or unreachable data. An expired reading is hidden. Open the phone app to renew after a PC restart or after about 24 hours. To stop sharing, switch off **Share with Apple Watch** on the phone. If disconnected, the last delivered summary can remain on the watch until the clearing update arrives or the reading expires.

The watch is read-only. It never receives filenames, paths, PC addresses, login keys or permissions to change transfers. The Watch simulator check uses synthetic sample data from a separately identified iPhone test build.

### Suggested cleanup

In Storage choose a PC folder and preview a space goal or Plex watch history. The planner uses exact file path matches. It skips uncertain or partially played files in the watched and unwatched filters. A watched season covers episodes currently in Plex.

Review the selected files and choose quarantine or permanent deletion. Quarantine leaves media on the same drive. Reopen the same folder to restore or remove quarantined files. Keep best version preferences apply on the device where you set them.

Open **More → Storage**, select a configured PC folder and tap **Find cleanup suggestions**. On Windows, open the folder cleaner, select a location, choose **Suggested cleanup** and click **Scan**. Nothing is selected initially. The list prioritizes possible copies, other editions and sample clips. Media modified at least 90 days ago and files of 5 GiB or more also qualify. Age refers to the last modification and says nothing about watch history.

- **Other editions** compares titles with a year or a season and episode. This is a filename match. Check cuts, picture quality, languages and HDR. Select the file to delete and check the other path on the review screen. Two editions shown as alternatives cannot be removed together.
- **Duplicates** looks for equal sizes and matching data samples. The PC checks every byte before deleting a selected copy and retains a matching file. Only these candidates can be bulk-selected in the media view. A mismatch stops the batch before any removal.
- **Old files** starts at 30 days. Use the filter button for 90, 180 or 365 days, size, sort order and saved scans. **Largest** shows eligible media by size. **Samples** finds files or folders marked Sample. Verify that the full release exists.
- The total represents files for review, including possible unique files. Protected titles are excluded. Search, filters and selection apply to the current page. Check full paths before confirming. Deletion is permanent. Select up to 100 media files per request. The phone needs full access and existing approvals still apply.
- Media scans look up to 16 levels down and stop after 60,000 file entries or 5,000 duplicate probes. Check a smaller subfolder if results are partial. Linked folders, offline files, hidden and system entries, sparse files and ISO images are excluded from media cleanup.
- **Archives & caches** retains the archive, empty folder and thumbnail cache workflows. **Browse media** is a separate read-only comparison.

### CarPlay and Siri

1. Connect the iPhone to the Windows app over home Wi-Fi or a private VPN. Open **This iPhone** and turn on **CarPlay & Siri**. Wait for the PC update time to appear. Use **Refresh dashboard** to request a new reading.
2. While parked, open iPhone **Settings → General → CarPlay → your car → Widgets → Add Widgets** and select **GlDrive status** or the dedicated **GlDrive Downloads**, **GlDrive Races**, **GlDrive Storage** and **GlDrive Alerts** widgets. They also work on the Home Screen. GlDrive uses a widget and Live Activities on CarPlay. There is no separate dashboard app icon.
3. Turn on **Transfer Live Activity** to follow active transfers. Choose download completion, failure and low-space alerts in the notification settings. Alerts are local to the phone and respect quiet hours. iOS decides when to run background refreshes. Events between readings may be missed.
4. Try asking Siri “Check GlDrive Remote” or “Check downloads in GlDrive Remote”. Replace downloads with races, storage, alerts or PC connection. Races report remaining files and direct FXP transfers when available. The storage warning threshold is 10 GiB free on the download drive.

The feature is off by default. Enabling it allows read-only status on shared displays and spoken answers while the phone is locked after its first unlock. The summary excludes file names, server names, paths and controls. The widget marks readings as old after a minute. Siri tries to reach the PC and identifies cached replies by timestamp. Reconnect in the app after about 24 hours or when GlDrive restarts on Windows. Turning off CarPlay & Siri clears the shared reading and access key. The separate Live Activity switch controls phone transfer activities.

### Voice assistant on iPhone

Open **More → Voice assistant** or **This iPhone → Voice assistant**. With CarPlay & Siri enabled, tap any topic for a spoken update without microphone access. You can also ask Siri to “Open voice assistant in GlDrive Remote”. Tap the microphone to speak in English and allow Microphone and Speech Recognition if prompted. The recognizer requires on-device English support. A tap on Stop ends the session. GlDrive does not save speech or transcripts.

- Try “How fast are my downloads?”, “How many files are remaining?”, “Is the PC connected?” or “How much space is free?”
- To manage a transfer, enable **Voice controls on iPhone** in the assistant on a connected, unlocked, full-access phone. Ask “Pause the download”, “Resume the download”, “Pause the race” or “Resume the race”. Say “Confirm” after the prompt, or “Cancel”. Each request needs one matching active or paused item. Queued downloads are excluded. The phone rechecks the session, item and state before sending the command. Confirmation expires after 30 seconds.
- Controls use the interactive phone connection. The widget, Siri summaries and CarPlay scene have read-only access. Existing PC approvals still apply. Turning off CarPlay & Siri also turns off voice controls.

### Optional CarPlay voice app

The default iPhone build uses widgets and Live Activities. A separate CarPlay icon requires Apple's voice-based conversational app entitlement. Developer Mode cannot supply it. Review [Apple's requirements](https://developer.apple.com/documentation/carplay/preparing-your-ios-app-for-carplay-development) before [requesting the entitlement](https://developer.apple.com/contact/carplay/). No request is submitted by the build or renewal scripts.

After Apple approves the capability for this App ID and the development profile includes it, add `-xcconfig CarVoice.xcconfig` to the Xcode build command for the GlDriveRemote scheme. This selects the voice-specific app manifest and entitlement while leaving the widget signature separate. Validate the resulting entitlements and test with CarPlay Simulator before use in a vehicle. The regular renewal command produces the standard widget build.

The optional scene opens a short voice session on activation, uses the system voice control template and speaks aggregate answers. Set up the microphone, recognition permission and CarPlay & Siri on the iPhone while parked. The scene has no interactive PC session, file browsing, transfer changes or spoken filenames. Apple decides eligibility.

### Saved scans and archive checks

In More → Storage → Archives & caches, choose the category, age, minimum size and search text. Expand Save these filters and name the scan. In Windows, use Save filters in Clean Folders. Saved scans are stored on the PC and paired phones see locations inside their current configured roots. Run a scan again to get fresh results. No selections or automatic deletions are saved. Removal checks the reviewed names, sizes and modification times for changes.

Use Check files in Windows Extractor or Check shown files in the iPhone queue. Select up to 100 pending archives to check a subset. Select readable picks the rows that passed. A successful check confirms read access and no known missing or empty volumes at that moment. It cannot prove that every part arrived or that the data is intact. It does not verify CRCs, decrypt or extract files.

### Cleanup and Extractor

Open More → Storage, choose a PC folder and tap Clean up. Select Archives, Caches or Empty folders. Filter by name, newest item age or total folder size. Select shown includes only eligible rows already displayed. Open Review to see the paths and estimated space before confirming permanent removal. The PC checks eligibility again before deletion. A media file beside archives does not prove a successful extraction. Check playback first. The cache scan matches only Thumbs.db and .DS_Store. Empty folder cleanup never removes the chosen root or a directory with contents. Media comparisons are read-only.

Windows has the same categories, protection list and review modes under Extractor → Clean Folders. Use the location list or Browse. Select visible respects the current filters. The 1,000-item limit applies to each removal.

In Extractor, choose archives or folders, filter by status, retry failed or cancelled rows, extract a selection or clear completed rows. On iPhone, Options for this run overrides output and conflict handling without resaving PC settings. Source archives are kept by default on the new phone batch controls. Windows Extract selected and Retry failed also keep the originals. Extract All on Windows still uses saved settings. Automatic watch settings stay on the PC. Older desktop versions only expose their supported actions.

### Recent improvements

- Storage lists the available PC locations immediately. Select one for a review or open the folder browser to navigate deeper. Unavailable locations are dimmed. The archive picker flags protected titles. A staged media import requires a configured staging folder.
- Forms clear dependent fields when a source, folder, server or wishlist entry changes. Review selected items individually, remove entries and check the resolved destination before confirming. Manual input remains available for new names. The race setup form can infer a section from an unambiguous configured source path.
- Open a live race to see **Direct FXP** when the desktop reports it. The desktop sends file contents between the two sites. The PC still coordinates control commands, reads directory listings and can fetch small verification manifests. An active speed estimate appears only once the destination reports growth. An unreported size is displayed as pending.
- The Windows app uses direct FXP for races, including routes that previously fell back to local relay. A direct connection failure is reported to the race engine. Large transfers have a bounded, size-aware completion timeout. If a destination stops listing a file after two confirmed sends at the same size, GlDrive stops resending that file there during this race. Standalone copy operations retain their own transfer policy.

### Choosing locations and options

Open **More → Storage → Browse cleanup locations**. The phone lists the PC’s configured download, category and library folders. Tap a row to see its subfolders, use **Up one level** to return, or tap **Use** beside the destination. Choose **Find archives** to review leftover archives or **Review media** to inspect large files. An unavailable folder cannot be selected. The browser excludes network shares, entire drive roots, hidden folders, system folders and linked folders. The PC checks permissions again when you run an action.

File downloads, extraction, library imports, FTP moves, race setup and supported advanced forms use the same chooser pattern. Set the server before selecting a site folder, channel or section. Set a series before selecting a season. Other choices include wishlist entries, queues, release names, Plex libraries, server shares, recent jobs, log components, snapshots and configuration paths. Filter the list and tap Refresh to recheck availability. Where supported, manual entry remains available for custom values or new names.

An older desktop may only provide configured top-level folders. The current Windows app supplies subfolder browsing and filtered file pages. Selections do not start a transfer or remove anything. Check the final paths shown in the confirmation before approving.

### Discovery and operations

Open **More** to browse the companion screens. Star a screen, server, folder or site query to put it on Overview. Saved favourites use the device pairing key and are removed when you unpair. The large widget and Shortcuts can open GlDrive views. They cannot approve an operation or bypass the app lock.

- Discover searches enabled sites, loaded downloads, the wishlist, Plex and recent public IRC messages. Turn on PreDB to send the search to that public service. The weekly picks button loads TMDB recommendations. Use Advanced site search for the full filters.
- Collections uses the PC’s latest library index to distinguish owned, downloading, wanted, missing and unknown films. Choose a movie or enter a TMDB movie ID. Refresh the index on the PC if ownership is uncertain. Only dated missing films offer the add action.
- Open a wishlist title to compare the first eight site candidates with its desktop quality profile. The Plex watchlist screen manages one-way imports. Adding a wish can trigger existing download rules.
- Daily briefing combines the PC’s 24-hour digest with the recent transfers still in the current list. Recovery centre links to failed transfers, server tools and race results. Live console reads the PC’s redacted recorder while open.
- Remote jobs lists recent operations for this device. Review an active job and request cancellation there. The desktop holds job records for up to 30 minutes or until it exits. The transfer and race queues have their own persistence.
- Choose Queue for later on a site release or Start time on a queued transfer or eligible waiting race. The PC accepts future times within 30 days. Race expiry and existing holds still apply. The PC must be awake with GlDrive running for work to start. The suggested queue order considers age, remaining bytes, retries and source availability. It requires confirmation and a matching queue revision.
- Network performance shows link speed, sampled traffic, PC request latency and time-of-day averages for sites with transfer timing data. Download history shows available stage timestamps. Library and Plex matches are separate checks and do not prove that an import succeeded.
- Storage projects disk space using known remaining download sizes. Scan configured local folders to review large files and possible duplicates. No media deletion is available on this screen. Protected titles apply to archive cleanup through the phone. An extracted media file beside an archive does not establish that the file is playable. Review the paths and verify playback before permanently deleting any archives.
- Automation rules previews retry settings, wishlist matching, race options and channel rules. Validate and approve changes to save them on the desktop. The iPhone adds no rules or scheduled tasks on its own.
- The matching desktop is required for storage, network reporting, per-item schedules, queue suggestions, IRC search and weekly picks. Existing screens remain available with older compatible PCs. Interactive notifications are local and require an active session. There is no background push service or TestFlight distribution in this package.

### Existing controls

- Overview → Customize shows or hides summary, shortcuts, recent activity, throughput, sites, reports, transfers and races. The transfer detail graph uses samples from the current connection. ETA estimates network transfer time, excluding verification and extraction.
- The clock on Downloads sets the PC’s daily start window across sites. Schedule changes use the latest configuration revision and require confirmation. Overnight windows are supported.
- Files → Select acts on up to 25 loaded entries. Download saves individual files into an allowed PC folder. Rename accepts one name. Move stays within the selected site. Delete is nonrecursive. Operations run one by one and successful changes remain in place if the batch is stopped.
- PreDB → Trending ranks titles and groups by non-nuked releases in the loaded results. Save search stores up to 25 encrypted terms on this iPhone. Unpairing clears them. The search page also offers upcoming movie shelves when the PC has TMDB access. Title details include recommendations and collection membership when provided by TMDB. Collection counts use wishlist matches.
- Wishlist → title → Automatic upgrades reads the desktop quality profiles. Enabling scored quality is a separate global decision. Applying an upgrade profile resumes monitoring for the selected title. The desktop controls acquisition and scoring.
- Notifications → Alerts and quiet hours uses iPhone local time. Tap a banner to open the corresponding feed or queue. Banners contain no release titles. The Plex activity view for full-access devices shows server response time, scan dates and up to 40 recently added or played titles if Plex supplies them.
- Older desktop builds may hide controls. A personal development profile requires periodic re-signing. The build includes no distribution credentials or push server. No profiles, signing keys or real device settings are included in the source archive.

### Connectivity and transfers

- In This iPhone, choose a saved route or test a connected PC. The timing includes the PC processing a protected status request. Automatic reconnection tries Tailscale IPv4, IPv6 and then the private LAN on cellular. Switching back to Wi-Fi prefers the LAN. A timed-out status probe closes the stalled session. Check the result of any interrupted action before repeating it.
- For a handoff test, start on home Wi-Fi with GlDrive open, switch off Wi-Fi and wait for Tailscale under Using. Run Test connection and verify a live refresh. Re-enable Wi-Fi and check the local route. A Tailscale ping alone does not verify the app.
- Search can group the visible results by title and episode, filter by size and keep eight recent searches in memory until unpairing or termination. Look up on TMDB sends the query to the PC’s configured metadata service. Upcoming adds a date picker, monitoring shortcut, credits and supported trailers. Wishlist has a poster grid, an owned-resolution filter inferred from release names, and a missing episode summary per season.
- Downloads → Reorder shows pending dispatch order per site. Moving a row takes effect immediately if the queue still matches. Batch pause, resume and retry use eligible selections of up to 100. Races → Select removes waiting requests and skips protected partials. Nothing in a batch deletes media.
- Plex → Now playing shows current streams and bandwidth. Controls require full access and approval. Player support varies. The PC checks session and media identifiers again before sending a command.
- In This iPhone, enable local banners, Live Activity or per-action verification as desired. Foreground banners cover changes detected while connected. CarPlay & Siri can also report changes observed during a background refresh. The release feed checks up to 30 recent entries every 20 seconds. Active transfers show counts and speed in a Live Activity. With CarPlay & Siri enabled, existing activities can refresh in the background on an iOS-controlled schedule. There is no background APNs service in this build. Add the medium Home Screen widget for four shortcuts. Shortcuts only navigate and respect the app lock.

## Discovery

Use **PreDB**, **Upcoming** and **Notifications** on Overview or More. The Windows app supports the upcoming.movies operation. Use it for the full 30-day TMDB selection. Older PC versions show saved movie dates.

- **PreDB** loads the latest 100 releases. Submit a search, filter the loaded results or load more. A release links to site search, race setup, Wishlist and the release timeline. PreDB entries are announcements and have no verified download path.
- **Notifications** shows the PC's retained releases. Filter by name, category and server, save a view, show unread entries or mark that view read. Mute a category on a site from a release and restore it in Saved views and mutes. The bell still opens alerts and problems. This feature runs inside the app and does not request system notification permission.
- **Upcoming** offers seven daily US broadcast and streaming schedules. Search TVMaze and open a show for the next episode. Movies uses the desktop's TMDB credentials. Following uses the next 30 days of saved episode and movie dates. Missing provider data can leave gaps.
- **Wishlist** and Upcoming show posters, genres, plots and ratings where available. Select an upcoming title to review its details, search sites or add it with a quality preference. Changing the suggested title or identity drops the suggested metadata.
- The iPhone connects directly to api.predb.net for latest releases and submitted searches and to api.tvmaze.com for schedules, submitted TV searches and episode details. The app requests poster paths from approved HTTPS image hosts (TMDB, TVMaze and Amazon) and caches decoded thumbnails in memory. No PC account key goes to the phone. A missing or blocked poster shows a media icon.

## Using the connected screens

- **Search** on Overview checks all mounted sites or one selected site. Expand the site summary for partial results. Filter by site, section, quality or words, then open a result to browse files, download, set up a race or prepare a wishlist entry. Recent searches stay in memory while this screen is open.
- **Wishlist** filters movies and shows by monitoring state, resolution and text. Use + to add a title. Select a title to edit it, pause monitoring, check owned releases, search or review missing episodes. The matches button shows pending decisions and cached suggestions. The PC checks season availability again when you confirm a download.
- **Files** opens a site browser. Tap a folder to enter it or the ellipsis for its actions. Download destinations are on the PC. Large folders and race history load in pages. Filters apply to loaded entries.
- **Races** separates running and waiting requests. Open a waiting race for its constraint, estimated timing when available, and participating sites. A live race shows destinations, per-file status, and transfers in flight. History lets you repeat a race or adjust the sites.
- **Downloads** has per-site, status and text filters. Select a transfer for progress, wait reasons, destination, and controls. Clearing history keeps files on the PC.

- **Servers** filters by connection state. Select a site for login usage, authentication holds, retry times, announcement health, file browsing and connection controls.
- **IRC** lists joined channels, history, private messages and unread counts from the PC. Search the last 200 messages of one conversation. Full log search stays on the PC.
- **Statistics** and **Activity** cover 1, 7, 30 or 90 days. Switch to race wins, select a site, or expand an incident. Open a release timeline from a result or a race.
- **Library** browses the latest inventory in pages of 100. Filtering applies to loaded pages. Refresh inventory explicitly to scan the PC and owned Plex servers. **Plex** lists libraries, people and owned servers. **Extractor** shows archive progress and the PC’s current overwrite and deletion policies before extraction.
- **Tuning agent** groups status, audit records, outcomes, freezes and memo. **Credentials** checks presence per service or site. **Desktop app** shows PC uptime, disk space, updates and restart controls. The ellipsis opens the full set of permitted tools for each screen.

## Using cellular data

A home LAN address alone cannot connect over cellular data without a route back to that LAN. One option is to connect the PC and iPhone to the same Tailscale network. Check that the Tailscale address appears in Settings → Remote on the PC. Apply remote settings again for the scoped firewall rule. Reconnect on home Wi-Fi once and check This iPhone for the Tailscale address. If the phone only has the home address, use Connect via Tailscale to enter the PC’s Tailscale IPv4 address. This tries the paired port, verifies the same desktop identity, and learns the desktop’s current addresses after authentication. Reconnect restores automatic selection. On cellular the app tries Tailscale IPv4, then IPv6, before private LAN addresses. On Wi-Fi it tries the LAN first. Keep GlDrive running while testing over cellular. Do not forward the listener port on the router. If the iPhone camera is black during pairing, stop iPhone Mirroring and use the phone directly.

## Scope

- The encrypted offline overview shows the timestamp of the oldest saved dashboard feed. Switch off Save encrypted overview in This iPhone to erase it. Only selected status fields, names, counters and timestamps are saved. Settings, credentials, paths, chat messages, alert bodies, and approval details stay out of this snapshot. The operating system can evict it if storage runs low.
- Open the bell for the alert inbox, standing problems and recent history. Acknowledge, snooze or reopen an alert, or preview a supported problem fix. More → Approvals shows eligible requests, the requesting client, and the time remaining.
- Select a race for per-site progress or a download for the controls appropriate to its current state. More → Statistics offers 1, 7, 30 or a custom number of days, with separate reports for traffic and wins. A dash indicates unavailable evidence.

- Overview, active transfers, server health, queued races, search results, wishlist editing, IRC conversations, remote directories, adding servers, editable settings, credentials and approvals.
- Advanced actions such as agent simulations, Plex sharing edits, staged import plans and configuration history still use schema-derived controls. Some take JSON arrays or objects.
- Full devices can review eligible pending requests from other desktop automation clients. Decisions require a signed approval. The existing desktop approval broker decides expiry and Windows-session lock behavior.
- Sensitive calls require a device signature. On hardware the first one prompts for user presence. The desktop controls the unlock period from zero to fifteen minutes. Tap Lock to end it. Credential results clear after thirty seconds or when leaving the screen. IRC history is requested on open, stays in memory for the visible conversation and is capped at 200 lines.
- Pairing and policy changes, certificate decisions, raw FiSH keys, desktop UI automation, the installer and saved extraction settings remain local. Extraction checks the queued paths and output against the permitted roots. No public endpoint, media streaming or push notification service is included.

## Validation and limits

A disposable Windows fixture exercised the encrypted protocol with synthetic data. The simulator rendered the live fixture, and a separate Swift test exercised enrollment, reconnect, catalog filtering, signed approvals, Lock and revocation. The test does not verify actual home Wi-Fi, cellular handover, Tailscale routing, firewall prompts, physical QR scanning, Secure Enclave authentication or production transfer throughput. Connectivity labels use network and socket observations and cannot always distinguish an offline PC from a filtered port. After a connection loss, check the refreshed state before repeating a write.

## Developer checks

The smoke checks exercise transfer action selection, private endpoint filtering, sign-in recovery, snapshot field selection, wrong-device rejection and tamper detection. Checks/OfflineTest.swift is an alternate entry point for an isolated simulator application with the bundle ID org.gldrive.remote.offlinecheck. Its --save launch writes synthetic data. A second launch reads it back. The --inbox and --stats launch arguments show fixture views. This target has no desktop connection and is excluded from the product.

From the iOS project directory on the Mac run the following commands.

```sh
swiftc -swift-version 6 -D REMOTE_PROTOCOL_TESTS Shared/StatusWire.swift App/Pairing.swift App/Transport.swift App/Catalog.swift App/Snapshot.swift Checks/RemoteSmoke.swift -o /tmp/gldrive-remote-smoke
/tmp/gldrive-remote-smoke </dev/null
swiftc -swift-version 6 -D REMOTE_PROTOCOL_TESTS Shared/StatusWire.swift App/Pairing.swift App/Transport.swift App/Catalog.swift App/LibraryModels.swift App/DeskModels.swift App/DiscoveryModels.swift App/ChoiceRules.swift Checks/WorkspaceChecks.swift -o /tmp/gldrive-workspace-checks
/tmp/gldrive-workspace-checks
xcodebuild -project GlDriveRemote.xcodeproj -scheme GlDriveRemote -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project GlDriveRemote.xcodeproj -scheme GlDriveRemote -configuration Debug -destination 'generic/platform=iOS Simulator' IPHONEOS_DEPLOYMENT_TARGET=26.5 build
```

From the Windows desktop checkout run the tests.

```powershell
dotnet test src/GlDrive.Tests/GlDrive.Tests.csproj
```

The optional SimulatorFixtureWhenRequested test uses GLDRIVE_SIM_FIXTURE as a temporary output path. The first line contains an ephemeral Windows loopback port, and the second contains a synthetic one-use offer. It expects a test-only local bridge from Mac loopback port 18757 to that Windows loopback port. The smoke executable accepts this fixture link on standard input with GLDRIVE_FIXTURE=1. It verifies the exact test endpoint and synthetic site before exercising mock actions. Delete the temporary file to end the test. Never pass a real pairing link to a test executable.

See PROTOCOL.md for the wire format and the remaining review work.
