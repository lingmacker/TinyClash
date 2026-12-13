import Foundation
import Testing
@testable import TinyClash

@Suite
struct StatusBarPanelTests {
    private let panelSize = NSSize(width: PanelMetrics.width, height: PanelMetrics.height)

    @Test func anchoredOriginCentersBelowStatusButtonWhenRoomAllows() {
        let visible = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let button = NSRect(x: 740, y: 944, width: 32, height: 38)

        let origin = PanelPositioning.anchoredOrigin(
            panelSize: panelSize,
            statusButtonFrame: button,
            visibleFrame: visible
        )

        #expect(origin.x == 576) // midX(756) - 180
        #expect(origin.y == 378) // 944 - 6 - 560
    }

    @Test func anchoredOriginClampsToRightAndLeftScreenEdges() {
        let visible = NSRect(x: 0, y: 0, width: 1512, height: 944)

        let rightButton = NSRect(x: 1460, y: 944, width: 40, height: 38)
        let rightOrigin = PanelPositioning.anchoredOrigin(
            panelSize: panelSize,
            statusButtonFrame: rightButton,
            visibleFrame: visible
        )
        #expect(rightOrigin.x == 1144) // 1512 - 360 - 8

        let leftButton = NSRect(x: 10, y: 944, width: 30, height: 38)
        let leftOrigin = PanelPositioning.anchoredOrigin(
            panelSize: panelSize,
            statusButtonFrame: leftButton,
            visibleFrame: visible
        )
        #expect(leftOrigin.x == 8)
    }

    @Test func anchoredOriginWorksOnNegativeCoordinateSecondaryDisplay() {
        let leftMonitor = NSRect(x: -1920, y: 0, width: 1920, height: 1055)
        let button = NSRect(x: -120, y: 1055, width: 88, height: 25)

        let origin = PanelPositioning.anchoredOrigin(
            panelSize: panelSize,
            statusButtonFrame: button,
            visibleFrame: leftMonitor
        )

        #expect(origin.x == -368) // 0 - 360 - 8
        #expect(origin.y == 489)  // 1055 - 6 - 560
    }

    @Test func clampedDraggedOriginPreventsHidingHeaderBehindMenuBarOrOffscreen() {
        let visible = NSRect(x: 0, y: 60, width: 1440, height: 815) // maxY = 875

        // Trying to drag above the menu bar clamps top edge to visible.maxY
        let tooHigh = PanelPositioning.clampedDraggedOrigin(
            NSPoint(x: 500, y: 400),
            panelSize: panelSize,
            visibleFrame: visible
        )
        #expect(tooHigh.y == 315) // 875 - 560

        // Trying to drag completely off the right edge keeps at least minVisibleHeaderWidth visible
        let tooFarRight = PanelPositioning.clampedDraggedOrigin(
            NSPoint(x: 1420, y: 200),
            panelSize: panelSize,
            visibleFrame: visible
        )
        #expect(tooFarRight.x == 1440 - PanelPositioning.minVisibleHeaderWidth)
    }

    @Test func isOriginReachableRejectsDisconnectedDisplayCoordinates() {
        let mainVisible = NSRect(x: 0, y: 0, width: 1512, height: 944)

        #expect(PanelPositioning.isOriginReachable(
            NSPoint(x: 400, y: 300),
            panelSize: panelSize,
            visibleFrames: [mainVisible]
        ))

        // Previously dragged to an external display on the left that is no longer connected
        #expect(!PanelPositioning.isOriginReachable(
            NSPoint(x: -1200, y: 300),
            panelSize: panelSize,
            visibleFrames: [mainVisible]
        ))
    }

    @Test func shouldAutoDismissRespectsPinVisibilityAndModalDialogs() {
        #expect(PanelPositioning.shouldAutoDismiss(isPinned: false, isVisible: true, hasModalWindow: false))
        #expect(!PanelPositioning.shouldAutoDismiss(isPinned: true, isVisible: true, hasModalWindow: false))
        #expect(!PanelPositioning.shouldAutoDismiss(isPinned: false, isVisible: false, hasModalWindow: false))
        #expect(!PanelPositioning.shouldAutoDismiss(isPinned: false, isVisible: true, hasModalWindow: true))
    }
}
