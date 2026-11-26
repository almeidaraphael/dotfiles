import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../.."
import "../shared"
import "notificationLogic.js" as NotifLogic

ColumnLayout {
    id: root

    required property var notification
    property int iconSize: 40
    property int imageHeight: 120
    property int bodyLines: 2
    // Collapsed duplicate copies (NotifLogic.groupNotifications) - shown as
    // a "×N" chip next to the summary instead of N identical cards.
    property int count: 1
    property string timeText: ""
    // The card overlays its close button where the timestamp sits, so the
    // timestamp yields that slot on hover instead of reserving extra width.
    property bool timeVisible: true
    property bool showUnseen: false

    spacing: Tokens.spaceSm

    readonly property var _split: NotifLogic.splitActions(root.notification.actions || [])
    readonly property var _bodyParts: NotifLogic.extractBodyImage(root.notification.body || "")
    readonly property var _origin: NotifLogic.extractOrigin(root._bodyParts.text)
    readonly property string _banner: NotifLogic.resolveNotificationBanner(root.notification)
    readonly property bool _critical: root.notification.urgency === 2
    readonly property string _meta: [root.notification.appName || "", root._origin.origin]
        .filter(function(s) { return s.length > 0 }).join(" · ")

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spaceMd

        Item {
            Layout.preferredWidth: root.iconSize
            Layout.preferredHeight: root.iconSize
            Layout.alignment: Qt.AlignTop

            ClippingRectangle {
                id: _iconFrame
                anchors.fill: parent
                radius: Tokens.radiusMd
                color: ThemeManager.active.base

                Text {
                    anchors.centerIn: parent
                    visible: _iconImg.status !== Image.Ready
                    text: "󰂚"
                    font.family: ThemeManager.active.fontMono
                    font.pixelSize: root.iconSize * 0.5
                    color: ThemeManager.active.accent
                }

                Image {
                    id: _iconImg
                    anchors.fill: parent
                    visible: status === Image.Ready
                    source: NotifLogic.resolveNotificationIcon(root.notification,
                        function(name) { return Quickshell.hasThemeIcon(name) ? Quickshell.iconPath(name) : "" },
                        function(id) { return DesktopEntries.byId(id) },
                        function(appName) { return DesktopEntries.heuristicLookup(appName) }) || Tokens.fallbackIcon
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            // Urgency lives on the icon, identical in toast and center:
            // critical gets an error ring, unseen gets an accent dot badge.
            Rectangle {
                visible: root._critical
                anchors { fill: parent; margins: -3 }
                radius: Tokens.radiusMd + 3
                color: "transparent"
                border.width: 2
                border.color: ThemeManager.active.error
            }

            Rectangle {
                visible: root.showUnseen && !root.notification.seen
                width: 10; height: 10; radius: 5
                anchors { right: parent.right; top: parent.top; margins: -3 }
                color: ThemeManager.active.accent
                border.width: 2
                border.color: ThemeManager.active.base
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spaceSm

                Text {
                    Layout.fillWidth: true
                    text: root._meta
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textXs
                    color: root._critical ? ThemeManager.active.error : ThemeManager.active.subtext
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.timeText.length > 0
                    opacity: root.timeVisible ? 1 : 0
                    text: root.timeText
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textXs
                    font.features: { "tnum": 1 }
                    color: ThemeManager.active.subtext
                    Behavior on opacity { enabled: !ConfigService.reduceMotion; NumberAnimation { duration: Tokens.durationFast } }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spaceXs

                // Shrinks to its text so the ×N chip hugs the summary instead
                // of drifting to the far edge under the timestamp. Measured via
                // TextMetrics: an eliding Text's own implicitWidth can latch
                // onto an elided width from an early, narrower layout pass.
                TextMetrics {
                    id: _summaryMetrics
                    text: root.notification.summary || ""
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textMd
                    font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: Math.ceil(_summaryMetrics.advanceWidth) + 2
                    text: root.notification.summary || ""
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textMd
                    font.bold: true
                    color: ThemeManager.active.text
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: root.count > 1
                    Layout.preferredHeight: 16
                    Layout.preferredWidth: _countText.implicitWidth + Tokens.spaceSm
                    radius: Tokens.radiusSm
                    color: Qt.rgba(ThemeManager.active.text.r, ThemeManager.active.text.g, ThemeManager.active.text.b, 0.12)

                    Text {
                        id: _countText
                        anchors.centerIn: parent
                        text: "×" + root.count
                        font.family: ThemeManager.active.fontUi
                        font.pixelSize: Tokens.textXs
                        font.features: { "tnum": 1 }
                        color: ThemeManager.active.text
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                // StyledText keeps the spec's body markup (b/i/u/a) but, unlike
                // RichText, collapses raw newlines - convert them explicitly.
                text: root._origin.text.trim().replace(/\n/g, "<br/>")
                textFormat: Text.StyledText
                linkColor: ThemeManager.active.accent
                onLinkActivated: function(link) { Qt.openUrlExternally(link) }
                font.family: ThemeManager.active.fontUi
                font.pixelSize: Tokens.textSm
                color: ThemeManager.active.text
                opacity: 0.78
                elide: Text.ElideRight
                maximumLineCount: root.bodyLines
                wrapMode: Text.Wrap
                visible: text.length > 0
            }
        }
    }

    ClippingRectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: root.imageHeight
        visible: root._banner.length > 0 && _heroImg.status === Image.Ready
        radius: Tokens.radiusMd
        color: "transparent"

        Image {
            id: _heroImg
            anchors.fill: parent
            source: root._banner
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: root.iconSize + Tokens.spaceMd
        spacing: Tokens.spaceSm
        visible: root._split.buttonActions.length > 0

        Repeater {
            model: root._split.buttonActions
            delegate: GlassButton {
                id: btn
                required property var modelData

                readonly property var _display: NotifLogic.actionDisplay(
                    modelData, root.notification.hasActionIcons || false)

                Layout.preferredHeight: 26
                Layout.preferredWidth: _display.mode === "icon" ? 36 : (_label.implicitWidth + Tokens.space2xl)
                Layout.alignment: Qt.AlignVCenter
                hovered: _btnMouse.containsMouse

                Text {
                    id: _label
                    anchors.centerIn: parent
                    visible: btn._display.mode === "text"
                    text: btn._display.mode === "text" ? btn._display.value : ""
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textSm
                    color: ThemeManager.active.text
                }

                Image {
                    anchors.centerIn: parent
                    visible: btn._display.mode === "icon"
                    width: 16; height: 16
                    source: btn._display.mode === "icon"
                        ? (Quickshell.hasThemeIcon(btn._display.value) ? Quickshell.iconPath(btn._display.value) : Tokens.fallbackIcon)
                        : ""
                    fillMode: Image.PreserveAspectFit
                }

                MouseArea {
                    id: _btnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.invokeAction(root.notification.id, btn.modelData.identifier)
                }
            }
        }
    }
}
