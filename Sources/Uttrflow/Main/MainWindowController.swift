// The main window's model and the controller that owns the window.

import AppKit
import UttrflowUX
import SwiftUI

/// Every page of the window as one value, so the sidebar never shows two different moments at once.
struct MainContent: Sendable, Equatable {
    /// Why the last change asked for on a page did not happen; drawn above whichever page is showing.
    var notice: MainNotice?
    /// The one-time notice about privacy choices that are gone, until it is answered.
    var earlierChoices: EarlierChoicesNotice?
    var home: HomePresentation
    var sidebar: SidebarPresentation
    var history: HistoryPresentation
    var dictionary: DictionaryPresentation
    var corrections: CorrectionsPresentation
    var insights: InsightsPresentation
    var snippets: SnippetsPresentation
    var diagnostics: DiagnosticsPresentation
    var account: AccountPagePresentation
    /// The dictation shortcut's keys, which an empty page draws as keycaps.
    var shortcutKeycaps: [String] = []
}

/// What the window is showing, in one place the view can watch.
@MainActor
@Observable
final class MainWindowModel {
    var page: MainTab
    var content: MainContent
    /// What the user has typed into the current page's search field; filtering is the presenters' decision.
    var searchQuery = ""
    /// What History was last searched for, kept while another page owns ``searchQuery`` so the field and the list agree on return.
    private var historyQuery = ""
    /// Which of a page's scopes is selected, as a raw identifier the app maps back to the page's own type.
    var scope = ""
    /// What is being typed into the snippet editor, held here so a refresh never takes the draft away.
    var snippetDraft = SnippetDraft()
    /// What is being typed into the word editor, held here for the same reason.
    var wordDraft = DictionaryDraft()
    /// Whether the sidebar is showing its names; chrome, not a decision, so no presenter builds it.
    var isSidebarExpanded: Bool
    /// Rises when something outside the window asks for the search field; the header watches it and takes focus.
    var searchFocusRequest = 0
    /// Whether the pane shows Settings rather than ``page``; the page is kept for when the user leaves.
    var showsSettings = false
    /// The Settings page's model, handed over the first time Settings is shown.
    var settings: SettingsViewModel?

    init(page: MainTab = .home, content: MainContent, isSidebarExpanded: Bool = false) {
        self.page = page
        self.content = content
        self.isSidebarExpanded = isSidebarExpanded
    }

    /// Puts the shared search field in step with the page now showing, after the page left was `old`.
    func pageDidChange(from old: MainTab) {
        if old == .history { historyQuery = searchQuery }
        searchQuery = page == .history ? historyQuery : (chrome.search?.query ?? "")
    }

    /// The chrome of whichever page is showing; a `switch`, so a tenth page fails to compile until handled.
    var chrome: MainPageChrome {
        switch page {
        // Home draws its own greeting, so the toolbar above it stays empty.
        case .home: MainPageChrome(title: "")
        case .history:
            MainPageChrome(
                title: SidebarPresenter.title(for: .history),
                caption: HistoryPresenter.caption,
                search: content.history.showsSearch
                    ? MainSearchField(
                        placeholder: HistoryPresenter.searchPlaceholder, query: searchQuery)
                    : nil)
        case .dictionary: content.dictionary.chrome
        case .corrections: content.corrections.chrome
        case .insights: content.insights.chrome
        case .snippets: content.snippets.chrome
        case .account: content.account.chrome
        }
    }
}

/// Owns the main window, built once and kept so reopening returns to the page the user left.
@MainActor
final class MainWindowController {
    /// Everything the pages can ask for, carried out by the app, which owns every window and the pasteboard.
    var onIntent: ((MainIntent) -> Void)?
    /// The pane left Settings or the window lost the keyboard, so a shortcut being recorded there ends.
    var onSettingsLostFocus: (() -> Void)?
    /// A search field was typed in. The app re-presents the page.
    var onSearch: ((String) -> Void)?
    /// A scope was picked. Same contract as ``onSearch``.
    var onScope: ((String) -> Void)?
    /// An inline editor was typed in; the presenter needs each keystroke to say whether Save is allowed.
    var onDraft: (() -> Void)?
    /// The window came into view, so pages skipped while it was out of sight can be built now.
    var onBecameVisible: (() -> Void)?
    /// The window came into or went out of sight, with which.
    var onVisibilityChange: ((Bool) -> Void)?

    /// Whether any of the window is on screen, which is when its pages are worth building.
    var isOnScreen: Bool {
        guard let window else { return false }
        return window.isVisible && window.occlusionState.contains(.visible)
    }

    /// The observer for the window's occlusion, removed with the window.
    private var occlusionObserver: (any NSObjectProtocol)?
    /// The observer for the window losing the keyboard, which ends a recording on the Settings page.
    private var resignKeyObserver: (any NSObjectProtocol)?

    /// Whether the window is kept out of capture, which the Privacy switch turns off.
    var hidesFromCapture = true {
        didSet {
            guard let window else { return }
            PrivateWindowSharing.apply(to: window, hidden: hidesFromCapture)
        }
    }

    private let model: MainWindowModel
    private var window: NSWindow?
    private let defaults: UserDefaults

    /// Whether the window is on screen, which a closed or minimised one is not.
    var isVisible: Bool { window?.isVisible == true }
    /// The page currently on screen, so the app can re-present the right one.
    var page: MainTab { model.page }
    /// Whether the pane is showing Settings, which the sidebar lights its Settings row for.
    var isShowingSettings: Bool { model.showsSettings }
    /// Whether the sidebar is showing its names, so the menu item can say which way choosing it will go.
    var isSidebarExpanded: Bool { model.isSidebarExpanded }
    /// What is in the snippet editor, so a save intent can be carried out against it.
    var snippetDraft: SnippetDraft { model.snippetDraft }
    /// The same, for the word editor.
    var wordDraft: DictionaryDraft { model.wordDraft }
    /// What the pages show now, so one page can be re-presented without rebuilding the others.
    var content: MainContent { model.content }

    /// Where the sidebar's width is remembered; not a setting, so `UserDefaults` and not the settings store.
    private static let sidebarExpandedKey = "com.uttrflow.window.sidebarExpanded"

    init(content: MainContent, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        model = MainWindowModel(
            content: content,
            isSidebarExpanded: Self.isSidebarExpanded(
                stored: defaults.object(forKey: Self.sidebarExpandedKey)))
    }

    /// Whether the sidebar opens with its names showing: yes, unless it was left collapsed.
    static func isSidebarExpanded(stored value: Any?) -> Bool {
        value as? Bool ?? true
    }

    /// Whether Find has anywhere to put the caret: a window on screen, on a page that has a search field.
    var canFocusSearch: Bool { isVisible && (model.showsSettings || model.chrome.search != nil) }

    /// Puts the caret in the page's search field, which is what Edit ▸ Find does.
    func focusSearch() {
        guard canFocusSearch else { return }
        model.searchFocusRequest += 1
    }

    /// Shows or hides the sidebar's names, and remembers which.
    func toggleSidebar() {
        model.isSidebarExpanded.toggle()
        defaults.set(model.isSidebarExpanded, forKey: Self.sidebarExpandedKey)
    }

    /// How many times the pages were replaced, so a build that took a while can tell it was overtaken.
    private(set) var updates = 0

    /// Replaces what the pages show. Cheap enough to call whenever anything changes.
    func update(_ content: MainContent) {
        updates += 1
        model.content = content
    }

    /// Puts the opening values into the snippet editor; the app reads what it holds back via `snippetDraft`.
    func editSnippet(_ draft: SnippetDraft?) {
        model.snippetDraft = draft ?? SnippetDraft()
    }

    /// The same, for the word editor.
    func editWord(_ draft: DictionaryDraft?) {
        model.wordDraft = draft ?? DictionaryDraft()
    }

    /// Brings the window up on `page`, building it the first time; the one entry point for every caller.
    func show(_ page: MainTab) {
        if model.showsSettings {
            model.showsSettings = false
            onSettingsLostFocus?()
        }
        model.page = page
        bringForward()
    }

    /// Brings the window up on the Settings page drawn from `settings`.
    func showSettings(_ settings: SettingsViewModel) {
        model.settings = settings
        model.showsSettings = true
        bringForward()
    }

    /// Builds the window the first time, then puts it in front of the user.
    private func bringForward() {
        let window = window ?? makeWindow()
        self.window = window
        // Asked for explicitly: opened from the menu bar or the Dock, nothing else brings the app forward.
        NSApplication.shared.activate()
        // Each opening asks again, so an app installed or launched since shows its real icon.
        if !window.isVisible { ApplicationIcons.shared.forget() }
        window.makeKeyAndOrderFront(nil)
    }

    /// Minimises to the Dock, as `minimisesWhileDictating` promises, so a click on the thumbnail brings it back.
    func minimise() {
        guard let window, window.isVisible else { return }
        window.miniaturize(nil)
    }

    /// Closes the window for good, as signing out does; the controller is not shown again.
    func close() {
        window?.close()
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: MainMetrics.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        window.title = MainPresenter.windowTitle
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // An empty unified toolbar sets the traffic lights inside the sidebar island, clear of its corner.
        window.toolbar = NSToolbar(identifier: "main")
        window.toolbarStyle = .unified
        window.contentMinSize = MainMetrics.minimumWindowSize
        // Kept rather than released, so reopening returns the user to the page they left.
        window.isReleasedWhenClosed = false
        PrivateWindowSharing.apply(to: window, hidden: hidesFromCapture)
        let hosting = NSHostingView(
            rootView: MainWindowView(
                model: model,
                onIntent: { [weak self] in self?.onIntent?($0) },
                onSearch: { [weak self] in self?.onSearch?($0) },
                onScope: { [weak self] in self?.onScope?($0) },
                onDraft: { [weak self] in self?.onDraft?() },
                onToggleSidebar: { [weak self] in self?.toggleSidebar() }))
        // No intrinsic size from SwiftUI, or the window grows to the tallest page; Docs/app-main-window.md.
        hosting.sizingOptions = []
        window.contentView = hosting
        window.center()
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.showsSettings else { return }
                self.onSettingsLostFocus?()
            }
        }
        // Closing, minimising, hiding the app and being covered all arrive as a change of occlusion.
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let isOnScreen = self.isOnScreen
                if isOnScreen { self.onBecameVisible?() }
                self.onVisibilityChange?(isOnScreen)
            }
        }
        return window
    }
}
