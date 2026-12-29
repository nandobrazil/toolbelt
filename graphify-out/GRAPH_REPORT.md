# Graph Report - toolbelt  (2026-12-28)

## Corpus Check
- 88 files · ~173,574 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1705 nodes · 4261 edges · 70 communities (56 shown, 14 thin omitted)
- Extraction: 92% EXTRACTED · 8% INFERRED · 0% AMBIGUOUS · INFERRED: 334 edges (avg confidence: 0.78)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Clipboard Picker UI
- MetricKit Crash Reporting
- App Usage and Audio Sampling
- macOS System Diagnostics Scanner
- Metric Charts and Sparklines
- Alert Throttling and Notifications
- Panel Sections and Cards
- Offscreen Landing Screenshot Generator
- Window Frame Memory Layout
- Clipboard History Capture Module
- Signed App Update Checker
- Release Notes and Engineering Guidelines
- App Entrypoint and Icon Generation
- Claude Accounts Menu Module
- Claude Account CLI Tool
- Switcher Grid Layout and Tests
- Main App Controller Orchestration
- Module Protocol and Accessibility Permissions
- Settings Views and Pages
- App Switcher Event Handling
- App Switcher Selection Controller
- Floating Panel and Hover Buttons
- Menu Bar Item Mover
- Menu Bar Extras Accessibility
- Accessibility Window Catalog
- Display and Crash Mode Enums
- Persistent Clipboard Archive Writer
- Menu Bar Overflow Controller
- Window Thumbnail Screen Capture
- System Monitor Relief Model
- Claude Account File Decoders
- Claude Account Files Reader
- Window Identity and Focus
- App Usage and Relief Cards
- Codable App Settings Models
- Menu Bar Layout Drag Editor
- Chevron Style and Launch Settings
- Settings Window and Main Menu
- Website Interactive Demo Script
- System Monitor Window Controller
- Claude Account Files Unit Tests
- Feedback Submission View Model
- App Icon and Duration Formatting
- Synthetic Mouse and Keyboard Events
- Live System Monitor Cards
- Codable Decoder Initializers
- File System Change Watcher
- Settings Navigation Sections
- SwiftUI Flow Layout
- Welcome Onboarding Window
- Website Asset Validation Script
- Localization Key Audit Script
- Feedback Window Delegate Controller
- App Language Preference Enum
- Claude Usage Window Parsing
- Panel Background Style Enum
- Menu Bar Notch Geometry
- Popup Window Collapse Helper
- Smoke Test Script
- Release and Notarization Script
- Deployment Script
- Running Release Script
- Swift Package Manifest
- App Bundle Assembly Script
- Signing Identity Creation Script
- Local Installation Script
- Landing Screenshots Capture Script
- Release Publishing Script
- Code Style Localization Policy
- Launch at Login Settings

## God Nodes (most connected - your core abstractions)
1. `AppController` - 44 edges
2. `AppKit` - 41 edges
3. `ClaudeAccountsModule` - 41 edges
4. `ClipboardPicker` - 41 edges
5. `SystemMonitorModule` - 40 edges
6. `AppSwitcherModule` - 39 edges
7. `AppUpdater` - 37 edges
8. `ClipboardStore` - 36 edges
9. `SwitchableWindow` - 34 edges
10. `AppUsage` - 33 edges

## Surprising Connections (you probably didn't know these)
- `color()` --references--> `NSColor`  [EXTRACTED]
  scripts/make-icon.swift → Sources/Toolbelt/AppSettings.swift
- `drawIcon()` --references--> `NSColor`  [EXTRACTED]
  scripts/make-icon.swift → Sources/Toolbelt/AppSettings.swift
- `Automated Release Job` --references--> `Homebrew Tap Cask (nandobrazil/tap/toolbelt)`  [EXTRACTED]
  .github/workflows/compatibility.yml → docs/releasing.md
- `Release Availability Gate Job` --shares_data_with--> `AppUpdater`  [INFERRED]
  .github/workflows/deploy-site.yml → docs/architecture.md
- `Production VPS Deploy Job` --references--> `Toolbelt Landing Kubernetes Deployment`  [INFERRED]
  .github/workflows/deploy-site.yml → infra/toolbelt.yaml

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Toolbelt Six-Module Suite** — docs_architecture_menu_bar_overflow_module, docs_architecture_app_switcher_module, docs_architecture_clipboard_module, docs_architecture_window_layout_module, docs_architecture_system_monitor_module, docs_architecture_claude_accounts_module [EXTRACTED 1.00]
- **Automated macOS Release and Distribution Pipeline** — github_workflows_compatibility_macos_matrix_job, github_workflows_compatibility_release_job, docs_releasing_release_pipeline, docs_releasing_homebrew_tap_cask, docs_releasing_radar_telemetry [EXTRACTED 1.00]
- **Landing Site Deployment and Update Feed Infrastructure** — github_workflows_deploy_site_workflow, github_workflows_redeploy_site_workflow, infra_toolbelt_kubernetes_deployment, infra_toolbelt_ingress, infra_toolbelt_cloudflare_only_middleware, site_index_landing_pt, site_en_index_landing_en [EXTRACTED 1.00]

## Communities (70 total, 14 thin omitted)

### Community 0 - "Clipboard Picker UI"
Cohesion: 0.05
Nodes (32): ImageIO, NSTableColumn, NSTableView, NSTableViewDataSource, NSTableViewDelegate, ClipboardPicker, PickerPanel, Bool (+24 more)

### Community 1 - "MetricKit Crash Reporting"
Cohesion: 0.05
Nodes (52): Encodable, Encoder, Int64, MetricKit, MXDiagnosticPayload, MXHangDiagnostic, MXMetricManagerSubscriber, CrashReporter (+44 more)

### Community 2 - "App Usage and Audio Sampling"
Cohesion: 0.06
Nodes (43): AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertySelector, CoreAudio, mach_timebase_info_data_t, ResponsibleProcess, AppUsage, AppUsageSampler (+35 more)

### Community 3 - "macOS System Diagnostics Scanner"
Cohesion: 0.10
Nodes (54): apfs_volume_usage(), application_name(), assess(), code_sign_clones(), collect_activity(), collect_battery(), collect_disk_usage(), collect_hardware() (+46 more)

### Community 4 - "Metric Charts and Sparklines"
Cohesion: 0.06
Nodes (36): NSView, BreakdownBar, BreakdownPart, ChartPalette, SparklineView, Bool, CGFloat, CGPoint (+28 more)

### Community 5 - "Alert Throttling and Notifications"
Cohesion: 0.07
Nodes (30): CoreGraphics, Foundation, Int32, NSAttributedString, NSMenuDelegate, AlertThrottle, Bool, Date (+22 more)

### Community 6 - "Panel Sections and Cards"
Cohesion: 0.09
Nodes (27): NSAccessibility, NSButton, NSImageView, NSStackView, NSView, NSColor, Int, CardBackground (+19 more)

### Community 7 - "Offscreen Landing Screenshot Generator"
Cohesion: 0.06
Nodes (39): CGImage, Hashable, NSAppearance, NSVisualEffectView, LandingScreenshots, OffscreenRendering, Samples, AnyObject (+31 more)

### Community 8 - "Window Frame Memory Layout"
Cohesion: 0.05
Nodes (35): Entry, Bool, CGFloat, CGRect, CGWindowID, WindowFrameMemory, FocusedWindow, AXUIElement (+27 more)

### Community 9 - "Clipboard History Capture Module"
Cohesion: 0.07
Nodes (28): DispatchSourceSignal, EventHotKeyRef, ClipboardModule, Bool, Data, Int, Set, String (+20 more)

### Community 10 - "Signed App Update Checker"
Cohesion: 0.08
Nodes (35): CryptoKit, Error, NSObject, Security, AppUpdater, Bool, Date, Int (+27 more)

### Community 11 - "Release Notes and Engineering Guidelines"
Cohesion: 0.06
Nodes (48): Toolbelt v0.1.0 Initial Release, Toolbelt v0.2.0 Release Notes, Toolbelt v0.3.0 Release Notes, Agent Engineering Guidelines (CLAUDE.md), Lightweight Footprint Principle (~20 MB RAM, 0% Idle CPU), Memory-Capped Build Policy (memcap), No Synthetic UI Testing Rule, AppController (+40 more)

### Community 12 - "App Entrypoint and Icon Generation"
Cohesion: 0.06
Nodes (28): AppKit, Combine, NSGradient, color(), drawIcon(), gradient(), CGFloat, NSRect (+20 more)

### Community 13 - "Claude Accounts Menu Module"
Cohesion: 0.12
Nodes (13): AccountBadge, ClaudeAccountsModule, Bool, CGFloat, Double, NSImage, NSMenu, NSStatusItem (+5 more)

### Community 14 - "Claude Account CLI Tool"
Cohesion: 0.18
Nodes (37): account_env(), account_json_path(), account_summary(), accounts(), active_account(), claude_command(), command_add(), command_dir() (+29 more)

### Community 15 - "Switcher Grid Layout and Tests"
Cohesion: 0.10
Nodes (16): ApplicationServices, Carbon, Bool, CGFloat, CGSize, Int, SwitcherGrid, Tile (+8 more)

### Community 16 - "Main App Controller Orchestration"
Cohesion: 0.14
Nodes (11): AnyCancellable, AnyObject, AppController, Bool, Double, NSObjectProtocol, NSStatusItem, Set (+3 more)

### Community 17 - "Module Protocol and Accessibility Permissions"
Cohesion: 0.10
Nodes (23): LocalizedError, NSMenuItem, AccessibilityPermission, ActionMenuItem, AppPaths, CommandLineTool, CommandLineToolError, failed (+15 more)

### Community 18 - "Settings Views and Pages"
Cohesion: 0.15
Nodes (30): ObservableObject, AppSettings, MenuBarLayoutEditor, AboutPage, AccessibilityStatusRow, AppSwitcherSettingsPage, ClaudeSettingsPage, ClipboardAppearanceSection (+22 more)

### Community 19 - "App Switcher Event Handling"
Cohesion: 0.15
Nodes (17): Bool, CGFloat, CGWindowID, Int, Never, NSCoder, NSEvent, NSImage (+9 more)

### Community 20 - "App Switcher Selection Controller"
Cohesion: 0.14
Nodes (9): AppSwitcherModule, Any, CGSize, DispatchWorkItem, NSObjectProtocol, pid_t, UInt32, NSImage (+1 more)

### Community 21 - "Floating Panel and Hover Buttons"
Cohesion: 0.14
Nodes (18): NSPanel, FloatingPanel, HoverButton, PanelAction, Any, Bool, CGFloat, Int (+10 more)

### Community 22 - "Menu Bar Item Mover"
Cohesion: 0.15
Nodes (19): Destination, MenuBarItemMover, MenuBarLayout, MenuBarLayoutItem, MenuBarLayoutTarget, before, endOfHidden, endOfVisible (+11 more)

### Community 23 - "Menu Bar Extras Accessibility"
Cohesion: 0.15
Nodes (15): CFTypeRef, MenuBarExtra, MenuBarExtras, AXUIElement, Bool, CGPoint, CGRect, CGWindowID (+7 more)

### Community 24 - "Accessibility Window Catalog"
Cohesion: 0.13
Nodes (12): AXUIElement, Bool, CGFloat, CGRect, Float, Int, NSRunningApplication, Set (+4 more)

### Community 25 - "Display and Crash Mode Enums"
Cohesion: 0.10
Nodes (24): CaseIterable, Identifiable, CrashReportMode, always, ask, never, InlineInfo, claudeAccount (+16 more)

### Community 26 - "Persistent Clipboard Archive Writer"
Cohesion: 0.22
Nodes (9): ClipboardArchive, ClipboardArchiveEntry, Image, Data, Date, DateFormatter, String, TimeInterval (+1 more)

### Community 27 - "Menu Bar Overflow Controller"
Cohesion: 0.18
Nodes (9): MenuBarOverflowModule, CGFloat, DispatchWorkItem, NSObjectProtocol, NSStatusItem, String, TimeInterval, Timer (+1 more)

### Community 28 - "Window Thumbnail Screen Capture"
Cohesion: 0.14
Nodes (14): ScreenCaptureKit, SCWindow, Notification, ScreenRecordingPermission, Bool, CGFloat, CGSize, CGWindowID (+6 more)

### Community 29 - "System Monitor Relief Model"
Cohesion: 0.17
Nodes (13): MonitorModel, ReliefStatus, finished, idle, waiting, working, Bool, pid_t (+5 more)

### Community 30 - "Claude Account File Decoders"
Cohesion: 0.20
Nodes (15): CodingKey, Decodable, Account, AccountState, CodingKeys, fetchedAtMs, utilization, LenientWindow (+7 more)

### Community 31 - "Claude Account Files Reader"
Cohesion: 0.27
Nodes (8): ClaudeAccountFiles, ClaudeAccountSummary, ClaudeSession, ClaudeStatusReport, Bool, Set, String, URL

### Community 32 - "Window Identity and Focus"
Cohesion: 0.14
Nodes (12): State, hidden, minimized, otherSpace, visible, CGWindowID, Function, pid_t (+4 more)

### Community 33 - "App Usage and Relief Cards"
Cohesion: 0.15
Nodes (8): AppUsageCard, PendingAction, PercentFormat, ReliefCard, Double, UInt64, IgnoredApplicationsSection, String

### Community 34 - "Codable App Settings Models"
Cohesion: 0.42
Nodes (13): Codable, Equatable, ServiceManagement, AppSwitcherSettings, ClaudeSettings, ClipboardPanelAppearance, ClipboardSettings, MenuBarSettings (+5 more)

### Community 35 - "Menu Bar Layout Drag Editor"
Cohesion: 0.18
Nodes (11): NSItemProvider, MenuBarChip, MenuBarDrag, MenuBarLayoutFooter, MenuBarLayoutRow, Bool, String, Void (+3 more)

### Community 36 - "Chevron Style and Launch Settings"
Cohesion: 0.17
Nodes (10): ChevronStyle, belt, chevron, dots, toolbox, LaunchAtLogin, ModuleDefaults, Bool (+2 more)

### Community 37 - "Settings Window and Main Menu"
Cohesion: 0.18
Nodes (5): MainMenuBuilder, SettingsWindowController, Notification, NSWindow, Void

### Community 38 - "Website Interactive Demo Script"
Cohesion: 0.14
Nodes (10): belt, clock, clockFormats, hero, menubar, panel, reducedMotion, settingsDialog (+2 more)

### Community 39 - "System Monitor Window Controller"
Cohesion: 0.20
Nodes (9): AppUsageRow, MonitorTab, live, report, MonitorWindowController, Bool, Notification, NSWindow (+1 more)

### Community 40 - "Claude Account Files Unit Tests"
Cohesion: 0.29
Nodes (3): ClaudeAccountFilesTests, Double, String

### Community 41 - "Feedback Submission View Model"
Cohesion: 0.20
Nodes (10): FeedbackModel, FeedbackView, Status, editing, queued, sending, sent, unavailable (+2 more)

### Community 42 - "App Icon and Duration Formatting"
Cohesion: 0.18
Nodes (8): Binding, AppIcon, DurationFormat, CGFloat, TimeInterval, ClaudeAccountRow, Bool, Color

### Community 43 - "Synthetic Mouse and Keyboard Events"
Cohesion: 0.29
Nodes (6): CGEventSource, CGEventType, CGKeyCode, CGPoint, TimeInterval, SyntheticMenuBarDrag

### Community 44 - "Live System Monitor Cards"
Cohesion: 0.18
Nodes (10): Card, CardHeadline, DiskCard, LiveMonitorView, MemoryCard, PressureBadge, ProcessorCard, SwapCard (+2 more)

### Community 46 - "File System Change Watcher"
Cohesion: 0.33
Nodes (6): FileWatcher, DispatchSourceFileSystemObject, DispatchWorkItem, String, TimeInterval, Void

### Community 47 - "Settings Navigation Sections"
Cohesion: 0.20
Nodes (10): SettingsSection, about, claude, clipboard, general, menuBar, support, switcher (+2 more)

### Community 48 - "SwiftUI Flow Layout"
Cohesion: 0.31
Nodes (7): Layout, ProposedViewSize, FlowLayout, CGFloat, CGRect, CGSize, Subviews

### Community 49 - "Welcome Onboarding Window"
Cohesion: 0.33
Nodes (5): Notification, NSWindow, Void, WelcomeView, WelcomeWindowController

### Community 50 - "Website Asset Validation Script"
Cohesion: 0.39
Nodes (6): assets_stamp(), main(), points(), problems(), refreshed(), webp_size()

### Community 51 - "Localization Key Audit Script"
Cohesion: 0.57
Nodes (6): flatten_interpolations(), main(), normalized_key(), translations(), used_keys(), without_interpolations()

### Community 52 - "Feedback Window Delegate Controller"
Cohesion: 0.40
Nodes (4): NSWindowDelegate, FeedbackWindowController, Notification, NSWindow

### Community 53 - "App Language Preference Enum"
Cohesion: 0.40
Nodes (4): AppLanguage, automatic, english, portuguese

### Community 54 - "Claude Usage Window Parsing"
Cohesion: 0.50
Nodes (3): ClaudeUsageWindow, Date, Int

### Community 55 - "Panel Background Style Enum"
Cohesion: 0.50
Nodes (4): PanelBackground, frosted, glass, solid

### Community 57 - "Popup Window Collapse Helper"
Cohesion: 0.50
Nodes (3): CGWindowID, pid_t, Set

## Knowledge Gaps
- **141 isolated node(s):** `PackageDescription`, `ServiceManagement`, `belt`, `chevron`, `dots` (+136 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **14 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppKit` connect `App Entrypoint and Icon Generation` to `Clipboard Picker UI`, `MetricKit Crash Reporting`, `App Usage and Audio Sampling`, `Metric Charts and Sparklines`, `Panel Sections and Cards`, `Offscreen Landing Screenshot Generator`, `Window Frame Memory Layout`, `Clipboard History Capture Module`, `Signed App Update Checker`, `Claude Accounts Menu Module`, `Switcher Grid Layout and Tests`, `Module Protocol and Accessibility Permissions`, `Settings Views and Pages`, `App Switcher Event Handling`, `Floating Panel and Hover Buttons`, `Menu Bar Item Mover`, `Menu Bar Extras Accessibility`, `Persistent Clipboard Archive Writer`, `Menu Bar Overflow Controller`, `Window Thumbnail Screen Capture`, `Window Identity and Focus`, `Codable App Settings Models`, `Menu Bar Layout Drag Editor`, `Settings Window and Main Menu`, `Feedback Submission View Model`, `Live System Monitor Cards`, `Welcome Onboarding Window`?**
  _High betweenness centrality (0.119) - this node is a cross-community bridge._
- **Why does `ClaudeAccountsModule` connect `Claude Accounts Menu Module` to `Alert Throttling and Notifications`, `Offscreen Landing Screenshot Generator`, `Clipboard History Capture Module`, `Signed App Update Checker`, `File System Change Watcher`, `Main App Controller Orchestration`, `Module Protocol and Accessibility Permissions`, `Claude Account Files Reader`?**
  _High betweenness centrality (0.084) - this node is a cross-community bridge._
- **Why does `AppController` connect `Main App Controller Orchestration` to `Alert Throttling and Notifications`, `Panel Sections and Cards`, `System Monitor Window Controller`, `Settings Window and Main Menu`, `Clipboard History Capture Module`, `Signed App Update Checker`, `Window Frame Memory Layout`, `App Entrypoint and Icon Generation`, `Claude Accounts Menu Module`, `Welcome Onboarding Window`, `App Switcher Selection Controller`, `Feedback Window Delegate Controller`, `Floating Panel and Hover Buttons`, `Menu Bar Overflow Controller`?**
  _High betweenness centrality (0.079) - this node is a cross-community bridge._
- **Are the 12 inferred relationships involving `AppController` (e.g. with `AppSwitcherModule` and `AppUpdater`) actually correct?**
  _`AppController` has 12 INFERRED edges - model-reasoned connections that need verification._
- **Are the 3 inferred relationships involving `ClaudeAccountsModule` (e.g. with `AppController` and `ClaudeAccountFiles`) actually correct?**
  _`ClaudeAccountsModule` has 3 INFERRED edges - model-reasoned connections that need verification._
- **What connects `PackageDescription`, `ServiceManagement`, `belt` to the rest of the system?**
  _146 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Clipboard Picker UI` be split into smaller, more focused modules?**
  _Cohesion score 0.05041075429424944 - nodes in this community are weakly interconnected._