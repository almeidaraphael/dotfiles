import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../.."
import "../shared"
import "notificationLogic.js" as NotifLogic

// First standalone panel anchored right instead of top (see
// .ui-craft/spec.md → Surface: Notification Center). Full-height right
// rail, not a compact top-anchored popup like the panels it replaces.
PanelWindow {
    id: root

    screen: PanelManager.activeScreen
    focusable: true
    anchors { top: true; bottom: true; right: true }
    margins.top: Tokens.spaceLg
    margins.bottom: Tokens.spaceLg
    implicitWidth: 400
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    property bool shouldBeActive: PanelManager.activePanel === "notificationCenter"
    property real offsetScale: shouldBeActive ? 0 : 1
    visible: shouldBeActive || offsetScale < 0.99

    margins.right: Tokens.spaceLg - (root.implicitWidth + Tokens.spaceLg) * root.offsetScale

    Behavior on offsetScale {
        enabled: !ConfigService.reduceMotion
        NumberAnimation { duration: Tokens.durationNormal; easing.type: Tokens.easeOut }
    }

    // Seen is marked on close, not open - otherwise the unread badges are
    // cleared before the panel has finished sliding in and never show.
    onShouldBeActiveChanged: {
        if (shouldBeActive) root.now = Date.now()
        else NotificationService.markAllSeen()
    }

    onVisibleChanged: if (visible) list.forceActiveFocus()

    property real now: Date.now()
    Timer {
        interval: 30000
        repeat: true
        running: root.visible
        onTriggered: root.now = Date.now()
    }

    readonly property var groups: NotifLogic.groupNotifications(NotificationService.notifications)

    // Expanded app groups by key; replaced wholesale so bindings re-evaluate.
    property var expanded: ({})
    function toggleGroup(key) {
        var e = Object.assign({}, expanded)
        e[key] = !e[key]
        expanded = e
    }

    function _allIds(group) {
        var ids = []
        group.entries.forEach(function(e) { ids = ids.concat(e.ids) })
        return ids
    }

    GlassPanel {
        anchors.fill: parent
        opacity: 1 - root.offsetScale
        focus: true
        Keys.onEscapePressed: PanelManager.close()

        ColumnLayout {
            anchors { fill: parent; margins: Tokens.spaceLg }
            spacing: Tokens.spaceMd

            PanelHeader {
                title: "Notifications"
                onCloseRequested: PanelManager.close()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spaceSm

                DndButton {}

                Text {
                    text: NotificationService.doNotDisturb ? "Do not disturb · on" : "Do not disturb"
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textSm
                    color: NotificationService.doNotDisturb ? ThemeManager.active.text : ThemeManager.active.subtext
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.doNotDisturb = !NotificationService.doNotDisturb
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    id: clearAll
                    visible: NotificationService.notifications.length > 0
                    text: "Clear all"
                    activeFocusOnTab: true
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textSm
                    font.underline: clearAll.activeFocus
                    color: _clearMouse.containsMouse || clearAll.activeFocus
                        ? ThemeManager.active.text : ThemeManager.active.subtext
                    Keys.onReturnPressed: NotificationService.dismissAll()
                    Keys.onSpacePressed:  NotificationService.dismissAll()
                    MouseArea {
                        id: _clearMouse
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.dismissAll()
                    }
                }
            }

            Column {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.groups.length === 0
                topPadding: parent.height * 0.3
                spacing: Tokens.spaceSm

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰂚"
                    font.family: ThemeManager.active.fontMono
                    font.pixelSize: Tokens.text4xl * 1.5
                    color: ThemeManager.active.subtext
                    opacity: 0.5
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "All caught up"
                    font.family: ThemeManager.active.fontUi
                    font.pixelSize: Tokens.textMd
                    color: ThemeManager.active.subtext
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.groups.length > 0
                clip: true
                spacing: Tokens.spaceLg
                model: root.groups
                focus: true
                boundsBehavior: Flickable.StopAtBounds

                delegate: ColumnLayout {
                    id: group
                    required property var modelData

                    readonly property bool _multi: modelData.entries.length > 1
                    readonly property bool _open: root.expanded[modelData.key] === true
                    readonly property var _visibleEntries: _open ? modelData.entries : modelData.entries.slice(0, 1)

                    width: ListView.view.width
                    spacing: Tokens.spaceSm

                    // App header only when there's something to group - a
                    // lone notification already names its app in the meta line.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Tokens.spaceXs
                        visible: group._multi
                        spacing: Tokens.spaceSm

                        Text {
                            text: group.modelData.appName || "Other"
                            font.family: ThemeManager.active.fontUi
                            font.pixelSize: Tokens.textSm
                            font.bold: true
                            color: ThemeManager.active.text
                        }
                        Text {
                            text: group.modelData.total
                            font.family: ThemeManager.active.fontUi
                            font.pixelSize: Tokens.textXs
                            font.features: { "tnum": 1 }
                            color: ThemeManager.active.subtext
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: group._open ? "Show less" : "Show all"
                            font.family: ThemeManager.active.fontUi
                            font.pixelSize: Tokens.textXs
                            color: _toggleMouse.containsMouse ? ThemeManager.active.text : ThemeManager.active.subtext
                            MouseArea {
                                id: _toggleMouse
                                anchors { fill: parent; margins: -4 }
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleGroup(group.modelData.key)
                            }
                        }
                        Text {
                            text: "󰅖"
                            font.family: ThemeManager.active.fontMono
                            font.pixelSize: Tokens.textSm
                            color: _groupClearMouse.containsMouse ? ThemeManager.active.text : ThemeManager.active.subtext
                            MouseArea {
                                id: _groupClearMouse
                                anchors { fill: parent; margins: -4 }
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotificationService.dismissMany(root._allIds(group.modelData))
                            }
                        }
                    }

                    Repeater {
                        model: group._visibleEntries

                        delegate: Item {
                            id: entry
                            required property var modelData
                            required property int index

                            // Collapsed groups peek as a stack: sheets behind
                            // the top card hint at what "Show all" reveals.
                            readonly property int _stack: (!group._open && group._multi)
                                ? Math.min(2, group.modelData.entries.length - 1) : 0

                            Layout.fillWidth: true
                            Layout.preferredHeight: card.height + _stack * 5

                            Repeater {
                                model: entry._stack
                                // Clipped to the strip below the card - the
                                // card is translucent, so any overlap would
                                // show through as a band.
                                delegate: Item {
                                    required property int index
                                    readonly property int depth: index + 1
                                    x: depth * 8
                                    y: card.height
                                    width: entry.width - depth * 16
                                    height: depth * 5
                                    clip: true
                                    opacity: 0.7 - depth * 0.2

                                    Rectangle {
                                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                        height: Tokens.radiusLg * 2
                                        radius: Tokens.radiusLg
                                        color: card._surface
                                        border.width: 1
                                        border.color: card.border.color
                                    }
                                }
                            }

                            NotificationCard {
                                id: card
                                width: parent.width
                                height: implicitHeight
                                notification: entry.modelData.notification
                                count: entry.modelData.count
                                timeText: NotifLogic.relativeTime(entry.modelData.notification.timestamp.getTime(), root.now)
                                bodyLines: 3
                                showUnseen: true

                                onActivated: {
                                    if (card._split.defaultAction) {
                                        NotificationService.invokeAction(entry.modelData.notification.id, card._split.defaultAction.identifier)
                                        PanelManager.close()
                                    } else if (group._multi && !group._open) {
                                        root.toggleGroup(group.modelData.key)
                                    }
                                }
                                onDismissRequested: NotificationService.dismissMany(entry.modelData.ids)
                            }
                        }
                    }
                }
            }
        }
    }
}
