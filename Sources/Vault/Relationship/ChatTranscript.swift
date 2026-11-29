import ChatLayout
import SwiftUI
import UIKit

private typealias Room = WatchlinkStyle.Room

/// One row of the transcript: a message (with its run's day break and footer),
/// the typing dots' fixed slot, or the empty-chat line. Rows are what the
/// collection view diffs; a changed row is reconfigured in place.
struct TranscriptRow: Equatable {
    enum Kind: Equatable {
        case empty
        case typing(Bool)
        case message(LocalMessage, position: MessageRun.Position, dayBreak: String?, footer: String?, firstInRun: Bool, highlighted: Bool)
    }

    let id: String
    let kind: Kind

    var message: LocalMessage? {
        if case .message(let message, _, _, _, _, _) = kind { return message }
        return nil
    }

    static func messageID(_ id: UUID) -> String { "m:" + id.uuidString }
    static let typingID = "typing"
    static let emptyID = "empty"

    static func rows(messages: [LocalMessage], typing: Bool, highlighted: UUID?) -> [TranscriptRow] {
        let runs = MessageRun.group(messages)
        var rows: [TranscriptRow] = []
        if runs.isEmpty { rows.append(TranscriptRow(id: emptyID, kind: .empty)) }
        for run in runs {
            for (index, message) in run.messages.enumerated() {
                let last = index == run.messages.count - 1
                rows.append(TranscriptRow(id: messageID(message.id), kind: .message(
                    message,
                    position: run.position(of: index),
                    dayBreak: index == 0 ? run.dayBreak : nil,
                    footer: last ? run.footer : nil,
                    firstInRun: index == 0,
                    highlighted: highlighted == message.id)))
            }
        }
        // Like iMessage: the dots are a row only while she types, and give way to her message.
        if typing { rows.append(TranscriptRow(id: typingID, kind: .typing(true))) }
        return rows
    }
}

/// Commands from the SwiftUI screen to the UIKit transcript.
@MainActor
final class TranscriptCommands {
    fileprivate weak var controller: TranscriptController?

    func scrollToBottom(animated: Bool = true) { controller?.scrollToBottom(animated: animated) }
    func jump(to messageID: UUID) { controller?.jump(to: messageID) }
}

/// The conversation's scrolling: a UICollectionView with ChatLayout, which keeps
/// the bottom in place through inserts, size changes and the keyboard inside the
/// same animation (what SwiftUI's ScrollView could not). Rows stay SwiftUI.
struct ChatTranscript: UIViewControllerRepresentable {
    let rows: [TranscriptRow]
    /// Partner name, whether actions are allowed: when it changes every row is redrawn.
    let contextKey: String
    let commands: TranscriptCommands
    let canReply: Bool
    let content: (TranscriptRow) -> AnyView
    let onReply: (LocalMessage) -> Void
    let onBack: () -> Void
    /// The edge swipe in progress (points pulled right), nil when let go without leaving.
    let onBackDrag: (CGFloat?) -> Void
    let onBottomChange: (Bool) -> Void

    func makeUIViewController(context: Context) -> TranscriptController {
        let controller = TranscriptController()
        commands.controller = controller
        update(controller)
        return controller
    }

    func updateUIViewController(_ controller: TranscriptController, context: Context) {
        commands.controller = controller
        update(controller)
    }

    private func update(_ controller: TranscriptController) {
        controller.content = content
        controller.canReply = canReply
        controller.onReply = onReply
        controller.onBack = onBack
        controller.onBackDrag = onBackDrag
        controller.onBottomChange = onBottomChange
        controller.apply(rows, contextKey: contextKey)
    }
}

final class TranscriptController: UIViewController, UICollectionViewDelegate, ChatLayoutDelegate, UIGestureRecognizerDelegate {
    var content: (TranscriptRow) -> AnyView = { _ in AnyView(EmptyView()) }
    var canReply = false
    var onReply: (LocalMessage) -> Void = { _ in }
    var onBack: () -> Void = { }
    var onBackDrag: (CGFloat?) -> Void = { _ in }
    var onBottomChange: (Bool) -> Void = { _ in }

    private let layout = CollectionViewChatLayout()
    private var collectionView: UICollectionView!
    private var dataSource: ChatLayoutDiffableDataSource<Int, String>!
    private var rows: [String: TranscriptRow] = [:]
    private var order: [String] = []
    private var contextKey = ""
    private var pending: (rows: [TranscriptRow], key: String)?

    /// How far the visible bottom is from the end of the content; kept when the
    /// visible height changes (keyboard, composer, tab bar) so the content moves with it.
    private var distanceFromBottom: CGFloat = 0
    /// At the very bottom by the reader's own doing: every later change in size (a new row,
    /// a row measuring itself, the keyboard) lands on the true bottom again. Only the
    /// reader scrolling away clears it.
    private var stickToBottom = true
    private var contentSizeObservation: NSKeyValueObservation?
    private var lastHeight: CGFloat = 0
    private var didInitialScroll = false
    private(set) var atBottom = true

    // Swipe to reply.
    private lazy var replyPan: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleReplyPan(_:)))
        pan.delegate = self
        return pan
    }()
    private weak var swipingCell: TranscriptCell?
    private var swipingMessage: LocalMessage?
    private var swipeArmed = false
    private let swipeFeedback = UIImpactFeedbackGenerator(style: .light)
    static let replyDistance: CGFloat = 56
    /// Swipes starting this close to the left edge go back instead (a thumb's width).
    static let backEdge: CGFloat = 40
    /// One pan does both: from the left edge it goes back, anywhere else on a row it replies.
    private enum PanMode { case reply, back }
    private var panMode: PanMode = .reply

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        layout.settings.interItemSpacing = 0
        layout.settings.interSectionSpacing = 0
        layout.settings.additionalInsets = UIEdgeInsets(top: 8, left: 0, bottom: 12, right: 0)
        layout.settings.estimatedItemSize = CGSize(width: UIScreen.main.bounds.width, height: 56)
        layout.keepContentOffsetAtBottomOnBatchUpdates = true
        layout.keepContentAtBottomOfVisibleArea = true
        layout.processOnlyVisibleItemsOnAnimatedBatchUpdates = false
        layout.delegate = self

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.keyboardDismissMode = .interactive
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.isPrefetchingEnabled = false
        collectionView.selfSizingInvalidation = .enabled
        layout.supportSelfSizingInvalidation = true
        collectionView.delegate = self
        collectionView.register(TranscriptCell.self, forCellWithReuseIdentifier: TranscriptCell.reuseID)
        view.addSubview(collectionView)
        contentSizeObservation = collectionView.observe(\.contentSize, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue != change.newValue else { return }
            MainActor.assumeIsolated { self?.holdBottom() }
        }

        dataSource = ChatLayoutDiffableDataSource(collectionView: collectionView) { [weak self] collectionView, indexPath, id in
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: TranscriptCell.reuseID, for: indexPath) as! TranscriptCell
            if let self, let row = self.rows[id] {
                cell.contentConfiguration = UIHostingConfiguration { self.content(row) }
                    .margins(.all, 0)
                    .minSize(width: 0, height: 0)
                cell.isMessage = row.message != nil
            }
            return cell
        }

        collectionView.addGestureRecognizer(replyPan)

        if let pending {
            self.pending = nil
            apply(pending.rows, contextKey: pending.key)
        }
    }

    // MARK: Data

    func apply(_ newRows: [TranscriptRow], contextKey newKey: String) {
        guard isViewLoaded, dataSource != nil else {
            pending = (newRows, newKey)
            return
        }
        let newOrder = newRows.map(\.id)
        let redrawAll = newKey != contextKey
        let changed = newRows.filter { row in redrawAll || (rows[row.id].map { $0 != row } ?? false) }.map(\.id)
        guard redrawAll || newOrder != order || !changed.isEmpty || dataSource.snapshot == nil else { return }

        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(newOrder, toSection: 0)
        let reconfigure = changed.filter { order.contains($0) && newOrder.contains($0) }
        if !reconfigure.isEmpty { snapshot.reconfigureItems(reconfigure) }

        let newMap = Dictionary(uniqueKeysWithValues: newRows.map { ($0.id, $0) })
        let first = dataSource.snapshot == nil || view.window == nil
        let mineAdded = newRows.last(where: { $0.message != nil }).flatMap { row -> Bool? in
            guard let message = row.message, !order.contains(row.id) else { return nil }
            return message.isMine
        } ?? false
        let wasAtBottom = atBottom

        let commit = { [weak self] in
            guard let self else { return }
            self.rows = newMap
            self.order = newOrder
            self.contextKey = newKey
        }
        if first {
            dataSource.applySnapshotUsingReloadData(snapshot, commitAlongsideUpdates: commit)
        } else {
            dataSource.apply(snapshot, animatingDifferences: !UIAccessibility.isReduceMotionEnabled,
                             commitAlongsideUpdates: commit) { [weak self] in
                // Our own message always comes into sight; theirs only when we were at the bottom.
                if mineAdded && !wasAtBottom { self?.scrollToBottom(animated: true) } else { self?.holdBottom() }
            }
        }
    }

    // MARK: Layout

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Opening the chat lands on the newest message, once the rows have their real heights.
        collectionView.layoutIfNeeded()
        scrollToBottom(animated: false)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let height = collectionView.bounds.height
        guard height > 0 else { return }
        if !didInitialScroll, !order.isEmpty {
            didInitialScroll = true
            collectionView.layoutIfNeeded()
            scrollToBottom(animated: false)
            lastHeight = height
            return
        }
        // The visible height changed (keyboard, composer, tab bar): this runs inside
        // that change's animation, so moving the content here moves it in step.
        if height != lastHeight, lastHeight > 0, !collectionView.isTracking {
            let target = stickToBottom ? maxOffset() : maxOffset() - distanceFromBottom
            collectionView.contentOffset.y = max(minOffset(), min(target, maxOffset()))
        }
        lastHeight = height
    }

    /// Rows measure themselves after they arrive; while stuck to the bottom, follow them.
    private func holdBottom() {
        guard stickToBottom, didInitialScroll, !collectionView.isTracking, !collectionView.isDecelerating else { return }
        let target = maxOffset()
        if abs(collectionView.contentOffset.y - target) > 0.5 {
            collectionView.contentOffset.y = target
        }
    }

    private func contentHeight() -> CGFloat { layout.collectionViewContentSize.height }
    private func minOffset() -> CGFloat { -collectionView.adjustedContentInset.top }
    private func maxOffset() -> CGFloat {
        max(minOffset(), contentHeight() - collectionView.bounds.height + collectionView.adjustedContentInset.bottom)
    }

    func scrollToBottom(animated: Bool) {
        guard collectionView != nil else { return }
        stickToBottom = true
        let target = CGPoint(x: 0, y: maxOffset())
        guard abs(collectionView.contentOffset.y - target.y) > 0.5 else { return }
        if animated {
            UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.collectionView.setContentOffset(target, animated: false)
            }
        } else {
            collectionView.setContentOffset(target, animated: false)
        }
    }

    func jump(to messageID: UUID) {
        stickToBottom = false
        guard let index = order.firstIndex(of: TranscriptRow.messageID(messageID)) else { return }
        collectionView.scrollToItem(at: IndexPath(item: index, section: 0), at: .centeredVertically, animated: true)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        stickToBottom = max(0, maxOffset() - scrollView.contentOffset.y) < 12
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { stickToBottom = max(0, maxOffset() - scrollView.contentOffset.y) < 12 }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let distance = max(0, maxOffset() - scrollView.contentOffset.y)
        // Only a real scroll moves the remembered distance; a height change about to be
        // compensated in viewDidLayoutSubviews must not overwrite it first.
        if scrollView.bounds.height == lastHeight || lastHeight == 0 { distanceFromBottom = distance }
        // Only the reader's own scrolling decides whether we follow the bottom.
        if scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating {
            stickToBottom = distance < 12
        }
        let bottom = distance < 60
        if bottom != atBottom {
            atBottom = bottom
            let notify = onBottomChange
            DispatchQueue.main.async { notify(bottom) }
        }
    }

    // MARK: ChatLayoutDelegate

    func sizeForItem(_ chatLayout: CollectionViewChatLayout, at indexPath: IndexPath) -> ItemSize {
        .estimated(CGSize(width: collectionView.bounds.width, height: 56))
    }

    func alignmentForItem(_ chatLayout: CollectionViewChatLayout, at indexPath: IndexPath) -> ChatItemAlignment {
        .fullWidth
    }

    func initialLayoutAttributesForInsertedItem(_ chatLayout: CollectionViewChatLayout, at indexPath: IndexPath,
                                                modifying originalAttributes: ChatLayoutAttributes,
                                                on state: InitialAttributesRequestType) {
        guard state == .invalidation, !UIAccessibility.isReduceMotionEnabled else { return }
        originalAttributes.alpha = 0
        originalAttributes.transform = CGAffineTransform(translationX: 0, y: 18).scaledBy(x: 0.96, y: 0.96)
    }

    func finalLayoutAttributesForDeletedItem(_ chatLayout: CollectionViewChatLayout, at indexPath: IndexPath,
                                             modifying originalAttributes: ChatLayoutAttributes) {
        originalAttributes.alpha = 0
    }

    // MARK: Gestures

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === replyPan else { return true }
        let velocity = replyPan.velocity(in: collectionView)
        guard velocity.x > 0, abs(velocity.x) > abs(velocity.y) * 1.6 else { return false }
        // Where the finger went down (the pan reports where it is now, a few points on).
        let start = replyPan.location(in: view).x - replyPan.translation(in: view).x
        if start < Self.backEdge {
            // Leaving the chat: never a reply, whatever row is under the finger.
            panMode = .back
            return true
        }
        panMode = .reply
        guard canReply else { return false }
        let point = replyPan.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point),
              indexPath.item < order.count,
              let message = rows[order[indexPath.item]]?.message,
              message.delivery != .failed, message.kind != .deleted,
              let cell = collectionView.cellForItem(at: indexPath) as? TranscriptCell else { return false }
        swipingCell = cell
        swipingMessage = message
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    @objc private func handleReplyPan(_ gesture: UIPanGestureRecognizer) {
        if panMode == .back {
            let translation = gesture.translation(in: view)
            switch gesture.state {
            case .changed:
                onBackDrag(max(0, translation.x))
            case .ended where (translation.x > 70 && abs(translation.y) < translation.x)
                || gesture.velocity(in: view).x > 600:
                onBack()
            default:
                onBackDrag(nil)
            }
            return
        }
        guard let cell = swipingCell else { return }
        switch gesture.state {
        case .began:
            swipeArmed = false
            swipeFeedback.prepare()
        case .changed:
            let x = min(max(0, gesture.translation(in: collectionView).x * 0.7), Self.replyDistance + 14)
            cell.setSwipe(x, progress: min(x / Self.replyDistance, 1))
            let armed = x >= Self.replyDistance
            if armed != swipeArmed {
                swipeArmed = armed
                if armed { swipeFeedback.impactOccurred() }
            }
        default:
            if swipeArmed, gesture.state == .ended, let message = swipingMessage { onReply(message) }
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0,
                           options: [.allowUserInteraction]) {
                cell.setSwipe(0, progress: 0)
            }
            swipingCell = nil
            swipingMessage = nil
            swipeArmed = false
        }
    }
}

/// A SwiftUI row in a UIKit cell, sized by its content, with the reply arrow
/// that shows while the row is pulled to the right.
final class TranscriptCell: UICollectionViewCell {
    static let reuseID = "TranscriptCell"
    var isMessage = false
    private let replyIcon = UIImageView(image: UIImage(systemName: "arrowshape.turn.up.left.fill"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        replyIcon.tintColor = UIColor(Room.sage)
        replyIcon.contentMode = .scaleAspectFit
        replyIcon.alpha = 0
        replyIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote)
        insertSubview(replyIcon, belowSubview: contentView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        replyIcon.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
        replyIcon.center = CGPoint(x: 26, y: bounds.midY)
    }

    func setSwipe(_ x: CGFloat, progress: CGFloat) {
        contentView.transform = x == 0 ? .identity : CGAffineTransform(translationX: x, y: 0)
        replyIcon.alpha = progress
        let scale = progress >= 1 ? 1.15 : 0.85
        replyIcon.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        setSwipe(0, progress: 0)
    }

    override func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        let attributes = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
        let fitted = contentView.systemLayoutSizeFitting(
            CGSize(width: layoutAttributes.size.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel)
        attributes.size = CGSize(width: layoutAttributes.size.width, height: ceil(fitted.height))
        return attributes
    }
}
