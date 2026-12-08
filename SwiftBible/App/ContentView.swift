//
//  ContentView.swift
//  SwiftBible
//
//  Created by Brandon Thomas.
//

import OSLog
import SwiftUI

struct ContentView: View {

    // MARK: Properties (Private)

    private static let logger = Logger(subsystem: "SwiftBible", category: "ContentView")

    private enum CurrentTab {
        case read
        case saved
        case settings
        case search
    }
    /// What tab are we on right now?
    @State private var selectedTab: CurrentTab = .read

    /// Mirrors tab bar minimization, derived from the bottom accessory's placement
    @State private var isTabBarExpanded = true

    /// Which focus tap is this?
    @State private var searchFocusRequest: Int = 0

    /// Is the passage picker sheet showing? Lives here (rather than tab bar accessory) so
    /// sheet survives iOS 26.3 replacing the accessory's view (see PassagePickerView)
    @State private var isPassagePickerPresented = false

    /// Zoom transition from the accessory's passage label to the picker sheet (iOS 27+ only)
    @Namespace private var passagePickerNamespace

    /// Verse actions' annotation editor session -- non-nil opens AnnotationEditorSheetView
    @State private var annotationEditor: AnnotationEditor?

    /// Recorded by AnnotationEditorSheetView.onSaveCompleted -- deselects on close
    @State private var didAnnotationSaveComplete = false

    /// Is the verse actions' highlight color popover showing?
    @State private var isHighlightPopoverPresented = false

    /// Accessory's pen button frame (global coordinates), reported by VerseActionsView
    ///
    /// Only read inside HighlightPopoverAnchor so updates don't re-run this body
    @State private var highlightButtonFrame: CGRect?

    /// Home Screen quick action handoff from the scene delegate
    private let quickActionRouter = QuickActionRouter.shared

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    ///
    /// Don't need "\." here because this is a type-based lookup for an observable instance
    /// placed into the environment: .environment(readerStore))
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.libraryStore environment value from current view environment
    @Environment(LibraryStore.self) private var libraryStore: LibraryStore

    /// What's our currently saved theme preference?
    @Environment(\.readerTheme) private var readerTheme: ReaderThemeResolved

    /// Observed for changeCount only; see .onChange below
    @Environment(\.libraryRepository) private var libraryRepository

    /// Observed for isConnected only; see .onChange below
    @Environment(NetworkMonitor.self) private var networkMonitor

    /// Required for AnnotationEditorSheetView
    @Environment(BibleCatalogStore.self) private var bibleCatalogStore: BibleCatalogStore

    // MARK: Properties (Private, Reader AutoLock)

    /// local preference
    @AppStorage(PreferencesStore.disableReaderAutoLockKey) private var disableReaderAutoLockKey = false

    /// Is SwiftBible foregrounded?
    @Environment(\.scenePhase) private var scenePhase

    /// Auto-lock is suppressed only while actively reading with the preference on
    private var shouldDisableIdleTimer: Bool {
        disableReaderAutoLockKey && selectedTab == .read && scenePhase == .active
    }

    /// Wraps selectedTab so user-driven tab changes are logged
    private var selectedTabBinding: Binding<CurrentTab> {
        Binding(
            get: { selectedTab },
            set: { newValue in
                // check for Search doubletap first
                if selectedTab == .search, newValue == .search {
                    searchFocusRequest += 1
                }
                // now we can set
                selectedTab = newValue
            }
        )
    }

    // MARK: Views

    /// Primary application body
    var body: some View {
        TabView(selection: selectedTabBinding) {
            Tab("Read", systemImage: "book", value: CurrentTab.read) {
                ReaderView()
                // TODO: Listen Mode (v1.1)
                // TODO: move to ViewModifier
                    //.listenModeButton(isTabBarExpanded: isTabBarExpanded)
            }
            Tab("Saved", systemImage: "bookmark", value: CurrentTab.saved) {
                LibraryView(onShowInReader: { selectedTab = .read })
            }
            Tab("Settings", systemImage: "switch.2", value: CurrentTab.settings) {
                SettingsView()
                    .font(.body)
            }
            Tab("Search", systemImage: "magnifyingglass", value: CurrentTab.search) {
                SearchView(onShowInReader: { selectedTab = .read },
                           focusRequest: searchFocusRequest)
                    .font(.body)
            }
        }
        .font(readerTheme.font(.body))
        .tabBarMinimizeBehavior($selectedTab.wrappedValue == CurrentTab.read ? .onScrollDown : .never) // added in iOS 26
//        .tabViewSearchActivation(.searchTabSelection) // added in iOS 26
        // "isEnabled" param added in iOS 26.1
        .tabViewBottomAccessory(isEnabled: $selectedTab.wrappedValue == CurrentTab.read && readerStore.loadState != .loading) {
            Group {
                if readerStore.selectedVerses == nil {
                    PassagePickerView(isPickerSheetPresented: $isPassagePickerPresented,
                                      presentationNamespace: passagePickerNamespace)
                } else {
                    VerseActionsView(annotationEditor: $annotationEditor,
                                     isHighlightPopoverPresented: $isHighlightPopoverPresented,
                                     highlightButtonFrame: $highlightButtonFrame)
                }
            }
            .background(TabBarExpansionReader(isExpanded: $isTabBarExpanded))
        }
        // Highlight popover hangs from a stand-in placed exactly over the accessory's pen
        //   button, whose frame VerseActionsView reports through highlightButtonFrame
        // On iOS 26.3, re-running this body rebuilds the accessory's view, which closes and
        //   reopens popovers attached inside it
        .overlay {
            HighlightPopoverAnchor(buttonFrame: $highlightButtonFrame,
                                   isPresented: $isHighlightPopoverPresented)
        }
        // Passage picker: presented from here because accessory's view can be
        //   deallocated mid-pres which dismisses any sheet it owns
        // Zoom only on iOS 27+: on iOS 26.3, zooming back into accessory on close fails
        //   UIKitTabBarBottomAccessory's _UIMorphable assertion and crashes
        .sheet(isPresented: $isPassagePickerPresented) {
            if #available(iOS 27.0, *) {
                PassagePickerSheetView()
                    .navigationTransition(.zoom(sourceID: PassagePickerView.presentationID,
                                                in: passagePickerNamespace))
            } else {
                PassagePickerSheetView()
            }
        }
        // Annotation editor: same reason as the passage picker
        .sheet(item: $annotationEditor,
               onDismiss: {
            // Deselect on close
            if didAnnotationSaveComplete {
                withAnimation(.snappy(duration: 0.35)) {
                    readerStore.selectedVerses = nil
                }
            }
            didAnnotationSaveComplete = false // reset
        }, content: { editor in
            AnnotationEditorSheetView(
                editor: editor,
                bibleCatalogStore: bibleCatalogStore,
                onSaveCompleted: {
                    didAnnotationSaveComplete = true
                })
                .presentationDragIndicator(.visible)
        })
        // A highlight popover belongs to one selection; never carry it into another
        .onChange(of: readerStore.selectedVerses) {
            isHighlightPopoverPresented = false
        }
        // Load Library data -- added here alongside existing .task in LibraryView
        // to prevent flashing of abbreviations on initial Library view load
        .task {
            // First load all annotations
            libraryStore.load()

            // Load book names for each annotation
            await libraryStore.loadMissingBookMetadata()
        }
        // Home Screen quick action: switch tabs, then clear so the same action can fire again
        // initial: true covers cold launch, where the action is set before this view appears
        .onChange(of: quickActionRouter.pending, initial: true) { _, action in
            guard let action else { return }
            switch action {
            case .read: selectedTab = .read
            case .saved: selectedTab = .saved
            case .search: selectedTab = .search
            }
            quickActionRouter.pending = nil
        }
        // Any annotation save/delete from anywhere (Reader, Library, editor sheet) bumps
        // changeCount; reload the Reader's per-passage annotation state here, once, so writers
        // never need to notify the Reader themselves
        // Lives on the root view because it stays on screen while any tab is visible
        .onChange(of: libraryRepository.changeCount) {
            readerStore.refreshPassageHighlights()
            // reload LibraryStore as well (otherwise it will only reload when focused)
            libraryStore.load()
            Task {
                await libraryStore.loadMissingBookMetadata()
            }
        }
        // Connection changes: reload failures/if we went offline; remove passages from screen
        // immediately if required; must run on every tab
        .onChange(of: networkMonitor.isConnected) { _, isConnected in
            guard let isConnected else { return }
            Task {
                await readerStore.networkConnectionChanged(isConnected: isConnected)
                await libraryStore.networkConnectionChanged(isConnected: isConnected)
            }
        }
        // Reader Auto-Lock
        .onChange(of: shouldDisableIdleTimer, initial: true) { _, disabled in
            UIApplication.shared.isIdleTimerDisabled = disabled
        }
    }
}

/// Invisible copy of the accessory's pen button frame that highlight popover hangs from
///
/// Made into own view so only this body re runs when pen's frame changes
private struct HighlightPopoverAnchor: View {

    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Pen button frame in global coordinates; nil until VerseActionsView first appears
    @Binding var buttonFrame: CGRect?

    /// Is the highlight color popover showing?
    @Binding var isPresented: Bool

    var body: some View {
        GeometryReader { proxy in
            if let buttonFrame {
                // global -> this overlay's local coordinates
                let origin = proxy.frame(in: .global).origin
                let localFrame = buttonFrame.offsetBy(dx: -origin.x, dy: -origin.y)

                Color.clear
                    .frame(width: localFrame.width, height: localFrame.height)
                    // attached before .position so it anchors to the pen's frame, not the full overlay
                    .popover(isPresented: $isPresented,
                             attachmentAnchor: .point(.top),
                             arrowEdge: .bottom) {
                        // Close popover before saving/deleting; both deselect
                        HighlightPickerView(
                            onCreateRequested: { color in
                                isPresented = false
                                readerStore.save(.highlight(color))
                            },
                            onDeleteRequested: {
                                isPresented = false
                                readerStore.deleteHighlights()
                            },
                            existingHighlightColors: readerStore.selectionHighlightColors
                        )
                    }
                    .position(x: localFrame.midX, y: localFrame.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: Xcode Canvas Previews

#Preview("Loaded") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(libraryRepository: PreviewFixtures.seededLibraryRepository()))
}

#Preview("Failed") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(throwWhenLoadingTranslations: true)))
}

#Preview("No Translations") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(translations: [])))
}

#Preview("No Books") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(books: [])))
}

#Preview("No Chapters") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(books: FakeBibleRepository.booksWithoutChapters)))
}

#Preview("Loading") {
    ContentView()
        .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(forceLoadingState: true)))
}
