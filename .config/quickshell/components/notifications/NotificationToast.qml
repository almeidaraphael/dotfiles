import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../.."
import "notificationLogic.js" as NotifLogic

// Root is the window itself (not a QtObject holding one in a property var):
// ids of a QtObject root aren't reachable from Repeater delegates inside a
// PanelWindow assigned to one of its properties.
PanelWindow {
    id: toastRoot

    readonly property int maxVisible: 3
    readonly property int cardWidth: 380

    screen: PanelManager.activeScreen
    anchors.top: true
    anchors.right: true
    margins.top: Tokens.spaceLg
    margins.right: Tokens.spaceLg
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    implicitWidth: cardWidth
    implicitHeight: toasts.length > 0 ? Math.max(1, toastColumn.implicitHeight) : 1

    // Plain JS array, not a ListModel: ListModel flattens entries to
    // QVariantMaps, and reading back the live Notification QObject inside
    // them segfaults Qt (fromQVariantMap) when a toast closes.
    property var toasts: []

    function _indexOf(id) {
        for (var i = 0; i < toasts.length; i++)
            if (toasts[i].id === id) return i
        return -1
    }

    // Animated exit - the slot plays its own slide/collapse and calls
    // _remove() once done, so neighbours slide up instead of jumping.
    function closeToast(id) {
        var i = _indexOf(id)
        if (i < 0) return
        var slot = toastRepeater.itemAt(i)
        if (slot) slot.dismiss()
        else toasts = toasts.filter(function(_, j) { return j !== i })
    }

    function _remove(id) {
        var i = _indexOf(id)
        if (i >= 0) toasts = toasts.filter(function(_, j) { return j !== i })
    }

    Column {
        id: toastColumn
        width: toastRoot.cardWidth
        spacing: 0

        Repeater {
            id: toastRepeater
            model: toastRoot.toasts

            // Newest first; only the top maxVisible are shown and counting
            // down - the rest wait, summarised by the "+N" pill below.
            delegate: Item {
                id: slot
                required property var modelData
                required property int index

                readonly property bool _shown: index < toastRoot.maxVisible
                readonly property bool _autoDismiss: NotifLogic.shouldAutoDismiss(modelData.urgency, modelData.expireTimeout)
                property bool closing: false
                property real reveal: 0

                width: toastRoot.cardWidth
                height: _shown ? (card.height + Tokens.spaceSm) * reveal : 0
                visible: _shown
                clip: reveal < 1

                function dismiss() {
                    if (closing) return
                    closing = true
                    if (ConfigService.reduceMotion || !_shown) toastRoot._remove(modelData.id)
                    else exitAnim.start()
                }

                Component.onCompleted: {
                    if (ConfigService.reduceMotion) reveal = 1
                    else enterAnim.start()
                }

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: slot; property: "reveal"; from: 0; to: 1; duration: Tokens.durationNormal; easing.type: Tokens.easeOut }
                    NumberAnimation { target: card; property: "x"; from: 48; to: 0; duration: Tokens.durationSlow; easing.type: Tokens.easeOut }
                    NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Tokens.durationNormal; easing.type: Tokens.easeOut }
                }

                SequentialAnimation {
                    id: exitAnim
                    ParallelAnimation {
                        NumberAnimation { target: card; property: "x"; to: 48; duration: Tokens.durationNormal; easing.type: Tokens.easeIn }
                        NumberAnimation { target: card; property: "opacity"; to: 0; duration: Tokens.durationNormal; easing.type: Tokens.easeIn }
                    }
                    NumberAnimation { target: slot; property: "reveal"; to: 0; duration: Tokens.durationFast; easing.type: Tokens.easeInOut }
                    ScriptAction { script: toastRoot._remove(slot.modelData.id) }
                }

                NotificationCard {
                    id: card
                    width: toastRoot.cardWidth
                    height: implicitHeight
                    notification: slot.modelData
                    fillAlpha: 0.82
                    progress: slot._autoDismiss ? countdown.value : -1

                    onActivated: {
                        if (card._split.defaultAction)
                            NotificationService.invokeAction(slot.modelData.id, card._split.defaultAction.identifier)
                        slot.dismiss()
                    }
                    onDismissRequested: slot.dismiss()
                }

                // Countdown drives both the progress bar and the dismissal;
                // pausing on hover gives time to read and reach the actions.
                QtObject { id: countdown; property real value: 1 }
                NumberAnimation {
                    target: countdown
                    property: "value"
                    from: 1; to: 0
                    duration: ConfigService.notificationTimeout || 3000
                    running: slot._autoDismiss && slot._shown && !slot.closing
                    paused: running && card.hovered
                    onFinished: slot.dismiss()
                }
            }
        }

        Item {
            visible: toastRoot.toasts.length > toastRoot.maxVisible
            width: toastRoot.cardWidth
            height: visible ? 28 : 0

            Rectangle {
                anchors.right: parent.right
                height: 26
                width: _moreText.implicitWidth + Tokens.space2xl
                radius: Tokens.radiusFull
                color: Qt.rgba(ThemeManager.active.base.r, ThemeManager.active.base.g, ThemeManager.active.base.b,
                               ThemeManager.active.blur ? 0.82 * ThemeManager.active.opacity : ThemeManager.active.opacity)
                border.width: 1
                border.color: ThemeManager.active.blur
                    ? Qt.rgba(1, 1, 1, 0.12)
                    : ThemeManager.active.border

                Text {
                    id: _moreText
                    anchors.centerIn: parent
                    text: "+" + (toastRoot.toasts.length - toastRoot.maxVisible) + " more"
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textXs
                    font.features: { "tnum": 1 }
                    color: ThemeManager.active.text
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PanelManager.toggle("notificationCenter")
                }
            }
        }
    }

    Connections {
        target: NotificationService
        function onNotificationAdded(n) {
            if (!NotificationService.doNotDisturb
                    && PanelManager.activePanel !== "notificationCenter")
                toastRoot.toasts = [n].concat(toastRoot.toasts)
        }
        function onNotificationClosed(id) {
            toastRoot.closeToast(id)
        }
    }

    // Center and toasts share the top-right corner; once the full list is
    // open the transient copies are redundant.
    Connections {
        target: PanelManager
        function onActivePanelChanged() {
            if (PanelManager.activePanel === "notificationCenter") toastRoot.toasts = []
        }
    }
}
