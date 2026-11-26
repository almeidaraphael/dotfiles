import QtQuick
import "../.."
import "notificationLogic.js" as NotifLogic

// Shared card chrome for NotificationToast and NotificationCenter, so both
// surfaces render the same surface, urgency treatment and close affordance.
Rectangle {
    id: root

    required property var notification
    property int count: 1
    property string timeText: ""
    property int bodyLines: 2
    property bool showUnseen: false
    // Toasts float over arbitrary windows, so they get a denser fill than
    // list cards that already sit on the center's own glass panel.
    property real fillAlpha: 0.45
    // Auto-dismiss countdown, 1 → 0; negative hides the bar.
    property real progress: -1

    readonly property bool hovered: _hover.hovered
    readonly property bool _critical: notification.urgency === 2
    readonly property var _split: NotifLogic.splitActions(notification.actions || [])

    signal activated()
    signal dismissRequested()

    implicitHeight: content.implicitHeight + Tokens.spaceMd * 2
    radius: Tokens.radiusLg

    readonly property color _surface: ThemeManager.active.blur
        ? Qt.rgba(ThemeManager.active.base.r, ThemeManager.active.base.g, ThemeManager.active.base.b,
                  root.fillAlpha * ThemeManager.active.opacity)
        : Qt.rgba(ThemeManager.active.overlay.r, ThemeManager.active.overlay.g, ThemeManager.active.overlay.b,
                  ThemeManager.active.opacity)

    color: root._critical
        ? Qt.rgba(ThemeManager.active.error.r * 0.18 + root._surface.r * 0.82,
                  ThemeManager.active.error.g * 0.18 + root._surface.g * 0.82,
                  ThemeManager.active.error.b * 0.18 + root._surface.b * 0.82,
                  Math.max(root._surface.a, 0.6))
        : root._surface

    border.width: 1
    border.color: root._critical
        ? Qt.rgba(ThemeManager.active.error.r, ThemeManager.active.error.g, ThemeManager.active.error.b, 0.55)
        : ThemeManager.active.blur
            ? Qt.rgba(1, 1, 1, 0.12)
            : Qt.rgba(ThemeManager.active.border.r, ThemeManager.active.border.g, ThemeManager.active.border.b, 0.9)

    HoverHandler { id: _hover }

    // Hover wash - declared before content so links and action buttons
    // inside it still receive their own clicks.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Qt.rgba(1, 1, 1, 0.05)
        opacity: root.hovered ? 1 : 0
        Behavior on opacity { enabled: !ConfigService.reduceMotion; NumberAnimation { duration: Tokens.durationFast } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: root._split.defaultAction ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.activated()
    }

    NotificationContent {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Tokens.spaceMd }
        notification: root.notification
        count: root.count
        timeText: root.timeText
        timeVisible: !root.hovered
        bodyLines: root.bodyLines
        showUnseen: root.showUnseen
    }

    // Close (and Chrome's per-site settings) take over the timestamp's slot
    // on hover, instead of permanently reserving a column on every card.
    Row {
        anchors { right: parent.right; top: parent.top; rightMargin: Tokens.spaceSm; topMargin: Tokens.spaceSm - 2 }
        spacing: 2
        opacity: root.hovered ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: !ConfigService.reduceMotion; NumberAnimation { duration: Tokens.durationFast } }

        Repeater {
            model: root._split.settingsAction ? ["settings", "close"] : ["close"]
            delegate: Rectangle {
                required property string modelData
                width: 22; height: 22
                radius: Tokens.radiusSm
                color: _iconMouse.containsMouse
                    ? Qt.rgba(ThemeManager.active.text.r, ThemeManager.active.text.g, ThemeManager.active.text.b, 0.14)
                    : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: modelData === "settings" ? "󰒓" : "󰅖"
                    font.family: ThemeManager.active.fontMono
                    font.pixelSize: Tokens.textSm
                    color: ThemeManager.active.text
                }

                MouseArea {
                    id: _iconMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: modelData === "settings"
                        ? NotificationService.invokeAction(root.notification.id, root._split.settingsAction.identifier)
                        : root.dismissRequested()
                }
            }
        }
    }

    Rectangle {
        visible: root.progress >= 0
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: root.radius; bottomMargin: 1 }
        width: Math.max(0, (parent.width - root.radius * 2) * root.progress)
        height: 2
        radius: 1
        color: ThemeManager.active.accent
        opacity: 0.7
    }
}
