//
//  ReaderViewController.swift
//  Aidoku (iOS)
//
//  Created by Skitty on 8/14/22.
//

import UIKit
import SwiftUI

class ReaderViewController: BaseObservingViewController {

    enum Reader {
        case paged
        case scroll
    }

    var chapter: Chapter
    var readingMode: ReadingMode = .rtl
    var defaultReadingMode: ReadingMode?

    var chapterList: [Chapter] = []
    var currentPage = 1
    private let mangaMetadata: Manga?
    private var progressSaveTask: Task<Void, Never>?
    private var lastQueuedProgress: String?
    private var previousIdleTimerDisabled: Bool?
    private var sessionElapsed: TimeInterval = 0
    private var sessionResumed: TimeInterval?
    private var sessionTimer: Timer?
    private var readingBadge: UILabel?
    private var readerShade: UIView?
    private var lastFeedbackChapter: String?
    private var developerHUD: UIHostingController<DeveloperPerformanceOverlay>?

    weak var reader: ReaderReaderDelegate?

    private lazy var activityIndicator = UIActivityIndicatorView(style: .medium)
    private lazy var toolbarView = ReaderToolbarView()
    private var toolbarViewWidthConstraint: NSLayoutConstraint?

    private lazy var barToggleTapGesture: UITapGestureRecognizer = {
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleBarVisibility))
        tap.numberOfTapsRequired = 1

        let doubleTap = UITapGestureRecognizer(target: self, action: nil)
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTap)

        tap.require(toFail: doubleTap)

        return tap
    }()

    var statusBarHidden = false

    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation {
        UIStatusBarAnimation.fade
    }
    override var prefersStatusBarHidden: Bool {
        statusBarHidden
    }
    override var prefersHomeIndicatorAutoHidden: Bool {
        statusBarHidden
    }

    init(chapter: Chapter, chapterList: [Chapter] = [], defaultReadingMode: ReadingMode? = nil, manga: Manga? = nil) {
        self.chapter = chapter
        self.mangaMetadata = manga
        self.chapterList = chapterList
        self.defaultReadingMode = defaultReadingMode
        super.init()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func configure() {
        view.backgroundColor = YoruTheme.developer && UserDefaults.standard.bool(forKey: "yoru.developer.oled") ? .black : .systemBackground
        navigationController?.navigationBar.prefersLargeTitles = false

        // navbar buttons
        navigationItem.leftBarButtonItems = [
            UIBarButtonItem(
                barButtonSystemItem: .close,
                target: self,
                action: #selector(close)
            ),
            UIBarButtonItem(
                image: UIImage(systemName: "list.bullet"),
                style: .plain,
                target: self,
                action: #selector(openChapterList)
            )
        ]
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(
                image: UIImage(systemName: "ellipsis"),
                style: .plain,
                target: nil,
                action: nil
            ),
            UIBarButtonItem(
                image: UIImage(systemName: "textformat.size"),
                style: .plain,
                target: self,
                action: #selector(openReaderSettings)
            )
        ]
        navigationItem.rightBarButtonItems?.first?.accessibilityLabel = "Reader actions"
        navigationItem.rightBarButtonItems?.first?.menu = UIMenu(children: [
            UIAction(title: "Next page", image: UIImage(systemName: "arrow.right")) { [weak self] _ in self?.advancePage(by: 1) },
            UIAction(title: "Previous page", image: UIImage(systemName: "arrow.left")) { [weak self] _ in self?.advancePage(by: -1) }
        ])

        // fix navbar being clear
        let navigationBarAppearance = UINavigationBarAppearance()
        let toolbarAppearance = UIToolbarAppearance()
        navigationBarAppearance.configureWithDefaultBackground()
        toolbarAppearance.configureWithDefaultBackground()
        navigationController?.navigationBar.standardAppearance = navigationBarAppearance
        navigationController?.navigationBar.compactAppearance = navigationBarAppearance
        navigationController?.navigationBar.scrollEdgeAppearance = navigationBarAppearance
        navigationController?.toolbar.standardAppearance = toolbarAppearance
        navigationController?.toolbar.compactAppearance = toolbarAppearance
        if #available(iOS 15.0, *) {
            navigationController?.toolbar.scrollEdgeAppearance = toolbarAppearance
        }

        loadNavbarTitle()

        // toolbar view
        toolbarView.sliderView.addTarget(self, action: #selector(sliderMoved(_:)), for: .valueChanged)
        toolbarView.sliderView.addTarget(self, action: #selector(sliderStopped(_:)), for: .editingDidEnd)
        toolbarView.translatesAutoresizingMaskIntoConstraints = false
        let toolbarButtonItemView = UIBarButtonItem(customView: toolbarView)
        toolbarButtonItemView.customView?.transform = CGAffineTransform.identity
        toolbarButtonItemView.customView?.heightAnchor.constraint(equalToConstant: 40).isActive = true
        toolbarViewWidthConstraint = toolbarButtonItemView.customView?.widthAnchor.constraint(equalToConstant: max(120, view.bounds.width - 48))

        toolbarItems = [toolbarButtonItemView]
        navigationController?.isToolbarHidden = false
        // Native iOS 26 toolbar layout replaces private pre-glass toolbar constraints.

        // loading indicator
        activityIndicator.startAnimating()
        activityIndicator.hidesWhenStopped = true
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(activityIndicator)

        // bar toggle tap gesture
        view.addGestureRecognizer(barToggleTapGesture)

        // set reader
        let readingModeKey = "Reader.readingMode.\(chapter.mangaId)"
        AidokuStorage.defaults.register(defaults: [readingModeKey: "default"])
        setReadingMode(AidokuStorage.defaults.string(forKey: readingModeKey))

        // load chapter list
        loadCurrentChapter()
    }

    override func constrain() {
        toolbarViewWidthConstraint?.isActive = true

        NSLayoutConstraint.activate([
            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    override func observe() {
        addObserver(forName: "Reader.settingsClosed") { [weak self] _ in
            guard let self, self.view.window != nil else { return }
            self.resumeReadingSession()
        }
        addObserver(forName: "Reader.overlaySettings") { [weak self] _ in
            guard let self, self.view.window != nil else { return }
            self.installReadingBadge()
        }
        addObserver(forName: "Reader.keepScreenAwake") { [weak self] _ in self?.updateScreenAwake() }
        addObserver(forName: "Reader.readingMode.\(chapter.mangaId)") { [weak self] _ in
            guard let self = self else { return }
            self.setReadingMode(AidokuStorage.defaults.string(forKey: "Reader.readingMode.\(self.chapter.mangaId)"))
            self.reader?.setChapter(self.chapter, startPage: self.currentPage)
        }
        addObserver(forName: "Reader.downsampleImages") { [weak self] _ in
            guard let self = self else { return }
            self.reader?.setChapter(self.chapter, startPage: self.currentPage)
        }
        addObserver(forName: "Reader.cropBorders") { [weak self] _ in
            guard let self = self else { return }
            self.reader?.setChapter(self.chapter, startPage: self.currentPage)
        }
        addObserver(forName: UIScene.willDeactivateNotification) { [weak self] _ in
            guard let self = self else { return }
            self.updateReadPosition()
            self.pauseReadingSession()
        }
        addObserver(forName: UIScene.didActivateNotification) { [weak self] _ in
            guard let self, self.view.window != nil, self.presentedViewController == nil else { return }
            self.resumeReadingSession()
        }
        addObserver(forName: "Yoru.flushReadingProgress") { [weak self] _ in
            self?.updateReadPosition()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pauseReadingSession()
        if let previousIdleTimerDisabled {
            UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
            self.previousIdleTimerDisabled = nil
        }
        guard currentPage >= 1 else { return }
        updateReadPosition()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if previousIdleTimerDisabled == nil { previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled }
        updateScreenAwake()
        resumeReadingSession()
        applyReaderExperiments()
        if YoruTheme.developer, developerHUD == nil {
            let hud = UIHostingController(rootView: DeveloperPerformanceOverlay())
            hud.sizingOptions = .intrinsicContentSize
            hud.view.backgroundColor = .clear
            hud.view.isUserInteractionEnabled = false
            add(child: hud)
            hud.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hud.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
                hud.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8)
            ])
            developerHUD = hud
        }
        if YoruTheme.developer && UserDefaults.standard.bool(forKey: "yoru.developer.oled") { view.backgroundColor = .black }
    }

    private func readerExperiment(_ key: String) -> Bool {
        YoruTheme.developer && UserDefaults.standard.bool(forKey: "yoru.developer.reader." + key)
    }
    private func applyReaderExperiments() {
        barToggleTapGesture.isEnabled = !readerExperiment("lockTaps")
        if readerExperiment("lockTaps") { showBars() }
        loadNavbarTitle()
        let amount = YoruTheme.developer ? min(0.5, max(0, UserDefaults.standard.double(forKey: "yoru.developer.reader.dim"))) : 0
        if amount > 0, readerShade == nil {
            let shade = UIView()
            shade.isUserInteractionEnabled = false
            shade.backgroundColor = .black
            shade.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(shade)
            NSLayoutConstraint.activate([
                shade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                shade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                shade.topAnchor.constraint(equalTo: view.topAnchor),
                shade.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
            readerShade = shade
        }
        readerShade?.alpha = amount
        if let readerShade { view.bringSubviewToFront(readerShade) }
        if let readingBadge { view.bringSubviewToFront(readingBadge) }
        if let developerHUD { view.bringSubviewToFront(developerHUD.view) }
    }

    private func pauseReadingSession() {
        if let sessionResumed { sessionElapsed += max(0, ProcessInfo.processInfo.systemUptime - sessionResumed) }
        sessionResumed = nil
        sessionTimer?.invalidate(); sessionTimer = nil
    }
    private func resumeReadingSession() {
        if sessionResumed == nil { sessionResumed = ProcessInfo.processInfo.systemUptime }
        installReadingBadge()
    }
    private func installReadingBadge() {
        sessionTimer?.invalidate(); sessionTimer = nil
        guard readerExperiment("pageBadge") || readerExperiment("sessionClock") else {
            readingBadge?.isHidden = true
            return
        }
        if readingBadge == nil {
            let badge = UILabel()
            badge.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            badge.textColor = .label
            badge.backgroundColor = UIColor.secondarySystemBackground.withAlphaComponent(0.9)
            badge.layer.cornerRadius = 12; badge.clipsToBounds = true
            badge.textAlignment = .center
            badge.isUserInteractionEnabled = false
            badge.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                badge.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -56),
                badge.heightAnchor.constraint(equalToConstant: 25),
                badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 115),
                badge.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -24)
            ])
            readingBadge = badge
        }
        updateReadingBadge()
        sessionTimer?.invalidate()
        sessionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateReadingBadge()
        }
    }
    private func updateReadingBadge() {
        var parts: [String] = []
        if readerExperiment("pageBadge"), let total = toolbarView.totalPages, total > 0 {
            parts.append("\(max(1, currentPage)) / \(total)")
        }
        if readerExperiment("sessionClock") {
            let elapsed = sessionElapsed + (sessionResumed.map { max(0, ProcessInfo.processInfo.systemUptime - $0) } ?? 0)
            let seconds = max(0, Int(elapsed))
            parts.append(String(format: "%d:%02d", seconds / 60, seconds % 60))
        }
        readingBadge?.text = "   " + parts.joined(separator: " · ") + "   "
        readingBadge?.isHidden = parts.isEmpty
        if let readingBadge { view.bringSubviewToFront(readingBadge) }
    }

    private func updateScreenAwake() {
        guard let previousIdleTimerDisabled else { return }
        UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled || AidokuStorage.defaults.bool(forKey: "Reader.keepScreenAwake")
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        coordinator.animate(alongsideTransition: nil) { _ in
            self.toolbarViewWidthConstraint?.constant = max(120, size.width - 48)
        }
    }

    func updateReadPosition(completed: Bool = false) {
        guard !AidokuStorage.defaults.bool(forKey: "General.incognitoMode"),
              let total = toolbarView.totalPages, total > 0, currentPage >= 1, currentPage <= total else { return }
        // Snapshot before suspending: the reader can switch chapters meanwhile.
        let chapter = chapter
        let page = currentPage
        let manga = mangaMetadata
        let isCompleted = completed || page == total
        let key = "\(chapter.sourceId)|\(chapter.mangaId)|\(chapter.id)|\(page)|\(total)|\(isCompleted)"
        guard key != lastQueuedProgress else { return }
        lastQueuedProgress = key
        let previous = progressSaveTask
        let backgroundSave = ReadingSaveBackgroundTask()
        progressSaveTask = Task { @MainActor [weak self] in
            defer { backgroundSave.finish() }
            await previous?.value
            let saved = await HistoryManager.shared.setProgress(
                chapter: chapter, progress: page, totalPages: total, completed: isCompleted, manga: manga
            )
            if !saved, self?.lastQueuedProgress == key { self?.lastQueuedProgress = nil }
        }
    }

    func loadChapterList() async {
        chapterList = (try? await SourceManager.shared.source(for: chapter.sourceId)?
            .getChapterList(manga: Manga(sourceId: chapter.sourceId, id: chapter.mangaId))) ?? []
    }

    func loadCurrentChapter() {
        if chapterList.isEmpty {
            Task {
                await loadChapterList()
            }
        }

        let (completed, startPage) = CoreDataManager.shared.getProgress(
            sourceId: chapter.sourceId,
            mangaId: chapter.mangaId,
            chapterId: chapter.id
        )
        if !completed, let startPage {
            currentPage = startPage
        } else {
            currentPage = -1
        }
        reader?.setChapter(chapter, startPage: currentPage)
    }

    func loadNavbarTitle() {
        let key = "\(chapter.sourceId)|\(chapter.mangaId)|\(chapter.id)"
        if let previous = lastFeedbackChapter, previous != key,
           readerExperiment("chapterFeedback") {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        lastFeedbackChapter = key
        if readerExperiment("hideTitles") {
            navigationItem.setTitle(upper: nil, lower: "Reader")
            return
        }
        navigationItem.setTitle(
            upper: chapter.volumeNum ?? 0 != 0 ? String(format: NSLocalizedString("VOLUME_X", comment: ""), chapter.volumeNum!) : nil,
            lower: chapter.title ?? chapter.chapterNum.map { String(format: NSLocalizedString("CHAPTER_X", comment: ""), $0) } ?? NSLocalizedString("CHAPTER", comment: "")
        )
    }

    @objc func openReaderSettings() {
        let vc = UINavigationController(rootViewController: ReaderSettingsViewController(mangaId: chapter.mangaId))
        pauseReadingSession()
        vc.presentationController?.delegate = self
        present(vc, animated: true) { [weak self, weak vc] in
            vc?.presentationController?.delegate = self
        }
    }

    @objc func openChapterList() {
        var view = ReaderChapterListView(chapterList: chapterList, chapter: chapter)
        view.chapterSet = { chapter in
            self.setChapter(chapter)
            self.loadCurrentChapter()
        }
        let vc = UIHostingController(rootView: view)
        present(vc, animated: true)
    }

    private func advancePage(by delta: Int) {
        guard let total = toolbarView.totalPages, total > 1 else { return }
        let page = min(total, max(1, (toolbarView.currentPage ?? 1) + delta))
        reader?.sliderStopped(value: CGFloat(page - 1) / CGFloat(total - 1))
    }
    override var canBecomeFirstResponder: Bool { true }
    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [], action: #selector(nextPageKey)),
         UIKeyCommand(input: " ", modifierFlags: [], action: #selector(nextPageKey)),
         UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(previousPageKey)),
         UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(close))]
    }
    @objc private func nextPageKey() { advancePage(by: 1) }
    @objc private func previousPageKey() { advancePage(by: -1) }

    @objc func close() {
        guard presentedViewController == nil else { return }
        if readerExperiment("confirmClose") {
            let message = AidokuStorage.defaults.bool(forKey: "General.incognitoMode") ? "Reading history is off in incognito mode." : "Your reading position will be saved."
            let alert = UIAlertController(title: "Close reader?", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Keep reading", style: .cancel))
            alert.addAction(UIAlertAction(title: "Close", style: .default) { [weak self] _ in self?.dismiss(animated: true) })
            present(alert, animated: true)
        } else { dismiss(animated: true) }
    }

    @objc func sliderMoved(_ sender: ReaderSliderView) {
        reader?.sliderMoved(value: sender.currentValue)
    }
    @objc func sliderStopped(_ sender: ReaderSliderView) {
        reader?.sliderStopped(value: sender.currentValue)
    }
}

// MARK: - Reading Mode
extension ReaderViewController {

    // swiftlint:disable:next cyclomatic_complexity
    func setReadingMode(_ mode: String?) {
        switch mode {
        case "rtl": readingMode = .rtl
        case "ltr": readingMode = .ltr
        case "vertical": readingMode = .vertical
        case "scroll", "webtoon": readingMode = .webtoon
        case "continuous": readingMode = .continuous
        case "default":
            let defaultMode = AidokuStorage.defaults.string(forKey: "Reader.readingMode")
            if defaultMode == "default" {
                setReadingMode("auto")
            } else {
                setReadingMode(defaultMode)
            }
        default: // auto
            // use given default reading mode
            if let defaultReadingMode = defaultReadingMode {
                readingMode = defaultReadingMode
            } else if CoreDataManager.shared.hasManga(sourceId: chapter.sourceId, mangaId: chapter.mangaId) {
                // fall back to stored manga viewer
                let sourceMode = CoreDataManager.shared.getMangaSourceReadingMode(
                    sourceId: chapter.sourceId,
                    mangaId: chapter.mangaId
                )
                if let mode = ReadingMode(rawValue: sourceMode) {
                    readingMode = mode
                } else {
                    readingMode = .rtl
                }
            } else {
                // fall back to rtl reading mode
                readingMode = .rtl
            }
        }

        if readingMode == .rtl {
            toolbarView.sliderView.direction = .backward
        } else {
            toolbarView.sliderView.direction = .forward
        }

        switch readingMode {
        case .ltr, .rtl, .vertical:
            setReader(.paged)
        case .webtoon, .continuous:
            setReader(.scroll)
        }
    }

    func setReader(_ type: Reader) {
        let pageController: ReaderReaderDelegate?
        switch type {
        case .paged:
            if !(reader is ReaderPagedViewController) {
                pageController = ReaderPagedViewController()
            } else {
                pageController = nil
            }
        case .scroll:
            if !(reader is ReaderWebtoonViewController) {
                pageController = ReaderWebtoonViewController()
            } else {
                pageController = nil
            }
        }
        if let pageController = pageController {
            reader?.remove()
            pageController.delegate = self
            reader = pageController
            add(child: pageController)
            pageController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                pageController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                pageController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                pageController.view.topAnchor.constraint(equalTo: view.topAnchor),
                pageController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }
        reader?.readingMode = readingMode
        applyReaderExperiments()
        if let hud = developerHUD { view.bringSubviewToFront(hud.view) }
    }
}

// MARK: - Reader Holding Delegate
extension ReaderViewController: ReaderHoldingDelegate {

    func getChapter() -> Chapter {
        chapter
    }

    func getNextChapter() -> Chapter? {
        guard
            var index = chapterList.firstIndex(of: chapter)
        else {
            return nil
        }
        let skipDuplicates = AidokuStorage.defaults.bool(forKey: "Reader.skipDuplicateChapters")
        let language = CoreDataManager.shared.getMangaChapterFilters(
            sourceId: chapter.sourceId, mangaId: chapter.mangaId
        ).language
        index -= 1
        while index >= 0 {
            let new = chapterList[index]
            if new.matchesReadingLanguage(of: chapter, preferredLanguage: language, availableChapters: chapterList)
                && (!skipDuplicates || !new.isDuplicateRelease(of: chapter)) {
                return new
            }
            index -= 1
        }
        return nil
    }

    func getPreviousChapter() -> Chapter? {
        guard
            var index = chapterList.firstIndex(of: chapter)
        else {
            return nil
        }
        let skipDuplicates = AidokuStorage.defaults.bool(forKey: "Reader.skipDuplicateChapters")
        let language = CoreDataManager.shared.getMangaChapterFilters(
            sourceId: chapter.sourceId, mangaId: chapter.mangaId
        ).language
        index += 1
        while index < chapterList.count {
            let new = chapterList[index]
            if new.matchesReadingLanguage(of: chapter, preferredLanguage: language, availableChapters: chapterList)
                && (!skipDuplicates || !new.isDuplicateRelease(of: chapter)) {
                return new
            }
            index += 1
        }
        return nil
    }

    func setChapter(_ chapter: Chapter) {
        guard self.chapter != chapter else { return }
        updateReadPosition()
        self.chapter = chapter
        currentPage = 0
        toolbarView.currentPage = nil
        toolbarView.totalPages = nil
        loadNavbarTitle()
    }

    func setCurrentPage(_ page: Int) {
        guard page > 0 && page <= toolbarView.totalPages ?? Int.max else { return }
        currentPage = page
        toolbarView.currentPage = page
        toolbarView.updateSliderPosition()
        if page == toolbarView.totalPages {
            setCompleted()
        } else {
            updateReadPosition()
        }
    }

    func setTotalPages(_ pages: Int) {
        toolbarView.totalPages = pages
        activityIndicator.stopAnimating()
        // Page controllers do not consistently emit a scroll/page-change
        // callback for their initial position. Persist that first visible page
        // once the page count is known so opening a chapter (including a
        // one-page chapter or an automatic chapter transition) creates history.
        guard pages > 0 else { return }
        setCurrentPage(min(max(currentPage, 1), pages))
    }

    func displayPage(_ page: Int) {
        toolbarView.displayPage(page)
    }

    func setCompleted() {
        updateReadPosition(completed: true)
        if AidokuStorage.defaults.bool(forKey: "Library.deleteDownloadAfterReading") {
            DownloadManager.shared.delete(chapters: [chapter])
        }
    }
}

// MARK: - Bar Visibility
extension ReaderViewController {

    @objc func toggleBarVisibility() {
        guard let navigationController = navigationController else { return }
        if navigationController.navigationBar.alpha > 0 {
            hideBars()
        } else {
            showBars()
        }
    }

    func showBars() {
        guard let navigationController = navigationController else { return }
        UIView.animate(withDuration: CATransaction.animationDuration()) {
            self.statusBarHidden = false
            self.setNeedsStatusBarAppearanceUpdate()
            self.setNeedsUpdateOfHomeIndicatorAutoHidden()
        } completion: { _ in
            if navigationController.toolbar.isHidden {
                navigationController.toolbar.alpha = 0
                navigationController.toolbar.isHidden = false
            }
            UIView.animate(withDuration: CATransaction.animationDuration()) {
                navigationController.navigationBar.alpha = 1
                navigationController.toolbar.alpha = 1
                self.view.backgroundColor = YoruTheme.developer && UserDefaults.standard.bool(forKey: "yoru.developer.oled") ? .black : .systemBackground
            }
        }
    }

    func hideBars() {
        guard let navigationController = navigationController else { return }
        UIView.animate(withDuration: CATransaction.animationDuration()) {
            self.statusBarHidden = true
            self.setNeedsStatusBarAppearanceUpdate()
            self.setNeedsUpdateOfHomeIndicatorAutoHidden()
        } completion: { _ in
            UIView.animate(withDuration: CATransaction.animationDuration()) {
                navigationController.navigationBar.alpha = 0
                navigationController.toolbar.alpha = 0
                self.view.backgroundColor = switch AidokuStorage.defaults.string(forKey: "Reader.backgroundColor") {
                case "system":
                    .systemBackground
                case "white":
                    .white
                default:
                    .black
                }
            } completion: { _ in
                navigationController.toolbar.isHidden = true
            }
        }
    }
}

extension ReaderViewController: UIAdaptivePresentationControllerDelegate {
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        resumeReadingSession()
    }
}
