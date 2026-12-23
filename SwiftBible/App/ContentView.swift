//
//  ContentView.swift
//  SwiftBible
//
//  Created by Brandon Thomas.
//

import OSLog
import SwiftPlatter
import SwiftUI

struct ContentView: View {

    // MARK: Properties (Private)

    private static let logger = Logger(subsystem: "SwiftBible", category: "ContentView")

    /// What tab are we on right now?
    @State private var selectedTab: AppTab = .read

    /// Has scrolling down the Reader collapsed the platter to a single row?
    @State private var isPlatterCollapsed = false

    /// Is Listen Mode open in the platter?
    @State private var isPlatterListenActive = false

    /// Is the passage picker sheet showing? Lives here because the platter swaps
    /// PassagePickerView out while collapsing, which would dismiss a sheet it owned
    @State private var isPassagePickerPresented = false

    /// Zoom transition from the platter's passage label to the picker sheet (iOS 27+ only)
    @Namespace private var passagePickerNamespace

    /// Verse actions' annotation editor session -- non-nil opens AnnotationEditorSheetView
    @State private var annotationEditor: AnnotationEditor?

    /// Recorded by AnnotationEditorSheetView.onSaveCompleted -- deselects on close
    @State private var didAnnotationSaveComplete = false

    /// Is the verse actions' highlight color popover showing?
    @State private var isHighlightPopoverPresented = false

    /// Platter's pen button frame (global coordinates), reported by VerseActionsView
    ///
    /// Only read inside HighlightPopoverAnchor so updates don't re-run this body
    @State private var highlightButtonFrame: CGRect?

    /// Search field focus; while typing, the platter drops its tab row so only the
    /// field sits above the keyboard
    @FocusState private var isSearchFocused: Bool

    /// Home Screen quick action handoff from the scene delegate
    private let quickActionRouter = QuickActionRouter.shared

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    ///
    /// Don't need "\." here because this is a type-based lookup for an observable instance
    /// placed into the environment: .environment(readerStore))
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Required for showListenMode
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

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

    /// All-in-one calculation for auto-lock
    private struct AutoLockModifier: ViewModifier {

        /// i.e. selectedTab == .read
        let isReading: Bool

        /// Is SwiftBible foregrounded?
        @Environment(\.scenePhase) private var scenePhase

        @AppStorage(PreferencesStore.disableReaderAutoLockKey)
        private var disableReaderAutoLockKey = false

        @Environment(ListenStore.self)
        private var listenStore: ListenStore

        /// Auto-lock is suppressed only while actively reading with the preference on OR while Listen is working
        private var shouldDisableIdleTimer: Bool {
            ((disableReaderAutoLockKey && isReading) || listenStore.state.keepsScreenAwake)
            && scenePhase == .active
        }

        func body(content: Content) -> some View {
            content
            // Reader Auto-Lock
                .onChange(of: shouldDisableIdleTimer, initial: true) { _, disabled in
                    UIApplication.shared.isIdleTimerDisabled = disabled
                }
        }
    }

    // MARK: Properties (Private, Platter)

    /// Row above the platter's tab bar, if any
    private var platterTopRow: PlatterTopRow? {
        PlatterTopRow.row(for: selectedTab,
                          loadState: readerStore.loadState,
                          hasSelection: readerStore.selectedVerses != nil,
                          isListenActive: isPlatterListenActive)
    }

    /// Collapse only applies while reading, and needs a row to collapse to
    private var effectiveCollapsed: Bool {
        isPlatterCollapsed && selectedTab == .read && platterTopRow != nil
    }

    /// Nearly full screen width while typing a search
    private var platterMetrics: PlatterMetrics {
        var metrics = PlatterMetrics()
        if selectedTab == .search && isSearchFocused {
            metrics.horizontalMargin = 8
        }
        return metrics
    }

    /// Listen button stays available while Listen is open, so it can always be closed
    private var isListenButtonHidden: Bool {
        selectedTab != .read || (readerStore.loadState != .loaded && !isPlatterListenActive)
    }

    /// Wraps selectedTab to catch a second tap on Search, which focuses its field
    private var selectedTabBinding: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { newValue in
                if selectedTab == .search, newValue == .search {
                    isSearchFocused = true
                }
                selectedTab = newValue
            }
        )
    }

    // MARK: Views

    /// Primary application body
    var body: some View {
        TabScreensView(selectedTab: $selectedTab,
                       isPlatterCollapsed: $isPlatterCollapsed)
        .font(readerTheme.font(.body))
        // Screens above this modifier get a bottom safe area that ends at the platter's top edge
        .platter {
            Platter(selection: selectedTabBinding,
                    tabs: AppTab.barTabs.map { PlatterTab($0, title: $0.title, systemImage: $0.systemImage) },
                    topRow: platterTopRow,
                    isCollapsed: effectiveCollapsed,
                    hidesTabRow: platterTopRow == .search && isSearchFocused,
                    onExpand: {
                        withAnimation(.snappy(duration: 0.35)) { isPlatterCollapsed = false }
                    },
                    top: { platterRowView($0, isCompact: false) },
                    compact: { platterRowView($0, isCompact: true) },
                    accessories: { platterAccessories })
                .platterMetrics(platterMetrics)
        }
        // Only Search's field rides above the keyboard; alerts with a text field (Settings) would
        //   otherwise lift the platter behind them
        .ignoresSafeArea(selectedTab == .search ? [] : .keyboard)
        // Highlight popover hangs from a stand-in placed exactly over the platter's pen button,
        //   whose frame VerseActionsView reports through highlightButtonFrame
        // Collapsing/expanding the platter swaps VerseActionsView, which would close a popover
        //   attached inside it
        .overlay {
            HighlightPopoverAnchor(buttonFrame: $highlightButtonFrame,
                                   isPresented: $isHighlightPopoverPresented)
        }
        // Passage picker: presented from here because the platter swaps PassagePickerView out
        //   when it collapses, which would dismiss a sheet it owned
        // Zoom only on iOS 27+: it crashed on iOS 26.3 when the label was in the system tab bar's
        //   accessory, and hasn't been tried there since
        .sheet(isPresented: $isPassagePickerPresented) {
            PassagePickerSheetView()
//            if #available(iOS 27.0, *) {
//                PassagePickerSheetView()
//                    .navigationTransition(.zoom(sourceID: PassagePickerView.presentationID,
//                                                in: passagePickerNamespace))
//            } else {
//                PassagePickerSheetView()
//            }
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
        // Listen Mode alerts, Auto-Advance, and pausing/stopping playback
        .listenMode(isActive: isPlatterListenActive)
        .onChange(of: selectedTab) {
            isPlatterCollapsed = false
            isSearchFocused = false
            // The Listen button only exists on Read
            if selectedTab != .read {
                isPlatterListenActive = false
            }
        }
        // Compile highlight/selection shaders before they're first needed
        .task {
            await VerseHighlightRenderer.compileShaders()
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
        // Auto-Lock (from either Listen or Preferences)
        .modifier(AutoLockModifier(isReading: selectedTab == .read))
        // Review Prompt usage tracking
        .modifier(ReviewPromptModifier(isReading: selectedTab == .read))
    }

    // MARK: Views (Platter)

    /// Content of the platter's top row, or of its collapsed row when isCompact
    @ViewBuilder
    private func platterRowView(_ row: PlatterTopRow, isCompact: Bool) -> some View {
        switch row {
        case .passagePicker:
            PassagePickerView(isPickerSheetPresented: $isPassagePickerPresented,
                              presentationNamespace: passagePickerNamespace,
                              isCompact: isCompact)
        case .verseActions:
            VerseActionsView(annotationEditor: $annotationEditor,
                             isHighlightPopoverPresented: $isHighlightPopoverPresented,
                             highlightButtonFrame: $highlightButtonFrame,
                             isCompact: isCompact)
        case .listen:
            if isCompact {
                ListenCompactRowView()
            } else {
                ListenPanelView()
            }
        case .search:
            // never compact; only the Reader collapses the platter
            SearchBarView(isFocused: $isSearchFocused)
        }
    }

    /// Circle buttons beside the platter's tab bar
    @ViewBuilder
    private var platterAccessories: some View {
        if preferencesStore.showListenMode {
            ListenPlatterButton(isActive: isPlatterListenActive,
                                action: listenButtonTapped)
                // hidden so tab bar keeps its width
                .platterHidden(isListenButtonHidden)
        }

        PlatterCircleButton(AppTab.search.title,
                            systemImage: AppTab.search.systemImage,
                            isSelected: selectedTab == .search) {
            withAnimation(.snappy(duration: 0.15)) {
                selectedTabBinding.wrappedValue = .search
            }
        }
    }

    // MARK: Functions (Private)

    /// Opens or closes Listen Mode
    ///
    /// While verse actions cover the Listen controls, brings the controls back instead of closing
    private func listenButtonTapped() {
        withAnimation(.bouncy(duration: 0.35)) {
            if isPlatterListenActive && readerStore.selectedVerses != nil {
                readerStore.selectedVerses = nil
            } else {
                isPlatterListenActive.toggle()
            }
        }
    }
}

/// Invisible copy of the platter's pen button frame that highlight popover hangs from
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
