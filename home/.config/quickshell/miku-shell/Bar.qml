// 상단 바 (waybar 대체). 바 자체는 투명하고 알약들이 떠 있다.
//   왼쪽: 음악 시각화(cava) ─ hover 하면 음악 앱(MusicState: Spotify 또는 유튜브 뮤직) 이전·재생·다음 서랍 ─ 가사
//         알약을 누르면 고른 앱 창이 팝업으로 뜨고 그 위에 탭 줄(MusicTabs.qml)이 나와 앱을 바꿀 수 있다 (2026-11-24)
//   가운데: 작업공간 섬 (회색 점, 지금 작업공간은 흰 알약, 누르면 바탕화면 고르기)
//   오른쪽: 시계(누르면 제어센터) ─ hover 하면 왼쪽으로 트레이 서랍 ─ 그 왼쪽에 시스템 상태 알약
//           (평소엔 숨음. CPU 85° 이상·백업 중/실패·iCloud 인증 7일 이내면 나타남, hover 하면 자세히)
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick

PanelWindow {
    id: bar
    property var controlCenter
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: home + "/.config/quickshell/miku-shell"
    function run(cmd) { Quickshell.execDetached(cmd) }

    color: "transparent"
    anchors { top: true; left: true; right: true }
    margins { top: 8; left: 8; right: 8 }
    implicitHeight: 32
    exclusiveZone: 32
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "miku-bar"

    property bool trayMenuOpen: false
    readonly property int gap: 7   // 알약 사이 간격 (마스터 지정: 모든 알약 사이 7px)

    // ── 오른쪽 위 hover 구역 (2026-12-07 마스터: '근처에서 마우스가 상단에 있기만 해도 알약 열리도록') ──
    //   알약 위에 정확히 있을 때만 열리면 늘었다 줄었다 해서, 다 열린 폭 + 120px 구역 어디든(바 위쪽 8px
    //   여백·오른쪽 끝 여백 포함, rightHot 투명 띠) 마우스가 있으면 열고, 벗어나면 0.4초 뒤에 닫는다.
    //   구역 폭은 고정값이다: 알약 폭을 따라 바꾸면 열릴 때마다 투명 띠 크기가 바뀌고, 그 순간 hover가 끊겨
    //   열림↔닫힘이 되풀이됐다(12-07 '마우스 올리고 있으면 늘었다 줄었다 해'). 다 열린 폭(~840) + 여유.
    readonly property real rightZoneWidth: 960
    //   barHover(바 전체)는 알약들과 형제라서, hover를 받는 알약(시계·트레이 아이콘)이 마우스 아래로 미끄러져
    //   오면 놓친다 → 알약들의 부모인 rightHover를 꼭 함께 본다(12-07 '아직도 그래').
    readonly property bool rightRaw: rightHover.hovered || rightHotHover.hovered
        || (barHover.hovered && barHover.point.position.x > bar.width - rightZoneWidth)
    property bool rightNear: false
    onRightRawChanged: {
        if (rightRaw) { rightCloseTimer.stop(); rightNear = true }
        else rightCloseTimer.restart()
    }
    Timer { id: rightCloseTimer; interval: 400; onTriggered: bar.rightNear = false }
    // 바 전체 hover: 창의 contentItem(모든 알약의 가장 바깥 부모)에 직접 붙인다.
    //   - 형제 Item(아래층)에 두면 알약·트레이 아이콘이 마우스를 가로채 놓쳤고(깜빡임),
    //   - 맨 위층(z 1000)에 두면 Spotify·AI 알약 등 아래 알약의 hover를 막았다(12-07 마스터).
    //   부모 HoverHandler는 자식 hover를 막지 않고, 크기·위치가 변하지 않아 놓치지 않는다.
    HoverHandler { id: barHover }
    property PanelWindow rightHot: PanelWindow {
        screen: bar.screen
        color: "transparent"
        anchors { top: true; right: true }
        implicitWidth: bar.rightZoneWidth + 8
        implicitHeight: 40
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom     // 창보다 아래, 바(Top)보다 아래 → 바 여백 자리에서만 마우스를 받는다
        WlrLayershell.namespace: "miku-bar-hot"
        Item { anchors.fill: parent; HoverHandler { id: rightHotHover } }
    }

    // ================= 왼쪽 =================
    // 이름은 옛날 그대로 spotify 지만, 지금 고른 음악 앱의 재생기다 (MusicState.qml)
    readonly property var spotify: MusicState.player
    readonly property bool hasTrack: spotify !== null && (spotify.trackTitle || "") !== ""

    Row {
        id: left
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: bar.gap

        // 시각화 + 미디어 서랍 (같은 hover 묶음)
        Item {
            id: mediaGroup
            width: cavaPill.width + drawer.width
            height: 32
            HoverHandler { id: mediaHover }

            Pill {
                id: cavaPill
                width: 101   // 알약 너비 고정 (막대 10개 시절 너비 그대로)
                onClicked: MusicState.toggle()
                // 둥근 막대 20개(알약 크기는 10개 시절 그대로, 막대만 가늘게). 소리 없는 칸은 회색 점, 소리 나는 칸은 Catppuccin 색이 천천히 흐름
                Row {
                    id: cavaRow
                    anchors.centerIn: parent
                    height: 14
                    spacing: 1
                    Repeater {
                        model: cava.levels
                        Rectangle {
                            required property int modelData
                            required property int index
                            anchors.bottom: parent.bottom
                            width: (79 - 19 * 1) / 20   // 줄 너비 79px(알약 양옆 여백 11px), 막대 3px
                            radius: width / 2
                            height: 4 + Math.min(7, modelData) / 7 * 10
                            color: modelData === 0 ? "#5a5a56" : cava.ring[(index + 2 * modelData + cava.shift) % cava.ring.length]
                            Behavior on height { NumberAnimation { duration: 60 } }
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                    }
                }
            }

            // 이전 · 재생 · 다음 (한 알약, hover 때만 미끄러져 나옴, 곡이 없으면 안 나옴)
            Item {
                id: drawer
                anchors.left: cavaPill.right
                height: 32
                readonly property real full: bar.gap + mediaPill.width
                width: (mediaHover.hovered || Quickshell.env("MIKU_BAR_OPEN") === "1") && bar.hasTrack ? full : 0
                clip: true
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                Pill {
                    id: mediaPill
                    x: bar.gap
                    hoverable: false
                    width: mrow.implicitWidth + 20
                    Row {
                        id: mrow
                        anchors.centerIn: parent
                        spacing: 4
                        MediaButton { name: "prev"; onClicked: if (bar.spotify) bar.spotify.previous() }
                        MediaButton {
                            name: bar.spotify && bar.spotify.isPlaying ? "pause" : "play"
                            big: true
                            onClicked: if (bar.spotify) bar.spotify.togglePlaying()
                        }
                        MediaButton { name: "next"; onClicked: if (bar.spotify) bar.spotify.next() }
                    }
                }
            }
        }

        // 가사
        Pill {
            id: lyricPill
            visible: lyrics.show
            readonly property real maxW: Math.max(120, island.x - left.x - mediaGroup.width - bar.gap * 2 - 14)
            width: Math.min(maxW, lyricRow.implicitWidth + 32)
            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            onClicked: MusicState.toggle()
            Item {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                clip: true
                Row {
                    id: lyricRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    // 제목 · 아티스트 (가사가 있으면 작고 흐리게, 170px 넘으면 흐름)
                    Item {
                        visible: lyrics.hasLyrics
                        width: Math.min(170, infoText.implicitWidth)
                        height: 20
                        anchors.verticalCenter: parent.verticalCenter
                        clip: true
                        Row {
                            id: marquee
                            spacing: 24
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property bool scroll: infoText.implicitWidth > 170
                            // 흐름이 멈추거나 제목이 바뀌면 처음 위치로 (안 하면 긴 제목→짧은 제목 때 칸 밖에 멈춰 안 보임)
                            property bool resetting: false
                            function rewind() { resetting = true; x = 0; resetting = false }
                            onScrollChanged: rewind()
                            Text { id: infoText; text: lyrics.info; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                                   onTextChanged: marquee.rewind() }
                            Text { visible: marquee.scroll; text: lyrics.info; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                            NumberAnimation on x {
                                running: marquee.scroll && lyricPill.visible && !marquee.resetting
                                loops: Animation.Infinite
                                from: 0
                                to: -(infoText.implicitWidth + 24)
                                duration: (infoText.implicitWidth + 24) * 25
                            }
                        }
                    }
                    // 지금 가사 줄: 바뀔 때 살짝 흐려졌다가 아래에서 올라오며 나타남
                    Text {
                        id: lineText
                        readonly property string target: lyrics.hasLyrics ? lyrics.line : lyrics.info
                        property real lift: 0
                        text: target
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.ExtraBold
                        font.letterSpacing: 0.6
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: lift
                        onTargetChanged: swap.restart()
                        SequentialAnimation {
                            id: swap
                            NumberAnimation { target: lineText; property: "opacity"; to: 0; duration: 90 }
                            ScriptAction { script: { lineText.text = lineText.target; lineText.lift = 6 } }
                            ParallelAnimation {
                                NumberAnimation { target: lineText; property: "opacity"; to: 1; duration: 180; easing.type: Easing.OutCubic }
                                NumberAnimation { target: lineText; property: "lift"; to: 0; duration: 180; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= 가운데: 작업공간 섬 =================
    Pill {
        id: island
        anchors.centerIn: parent
        // 작업공간이 하나일 때 시계 알약과 같은 너비 (waybar 때와 같음)
        width: dots.implicitWidth + clock.width - 24
        // 2026-11-20 마스터 요청 '더 역동적으로': 창 애니메이션처럼 통통 튀는 스프링 (이전판 ~/.local/share/backups/miku-shell-anim-20261120/)
        Behavior on width { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.25 } }
        onClicked: bar.run([bar.home + "/.local/bin/popup-toggle", "title:Waytrogen - Iced", "waytrogen"])
        readonly property int active: Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace
                                      ? Hyprland.focusedMonitor.activeWorkspace.id : -1
        // 창이 열리고 닫히고 옮겨질 때 창 목록(위치·떠 있음)을 다시 읽는다
        property int winTick: 0
        // 2026-11-20 마스터: 선택한 창 막대만 그 프로그램 대표색 (알약·점 테마는 고정). 모르는 앱은 기본 진한 회색.
        readonly property var appColors: ({
            "discord": "#5865f2", "vesktop": "#5865f2",
            "zen": "#f76f53", "firefox": "#ff7139",
            "kitty": "#e0a458", "yazi": "#e0c068",
            "miku-tui": "#39c5bb", "miku-greeter": "#39c5bb",
            "com.anthropic.claude": "#d97757",
            "spotify": "#1db954", "com.github.th-ch.youtube-music": "#ff0033", "chrome-music.youtube.com__-default": "#ff0033",
            "obsidian": "#7c3aed",
            "org.gnome.nautilus": "#4a86cf", "org.gnome.papers": "#c64600",
            "1password": "#1a8cff", "localsend": "#008080",
            "code": "#23a9f2", "codium": "#23a9f2"
        })
        function appColor(t) {
            const c = t && t.lastIpcObject ? String(t.lastIpcObject["class"] || "").toLowerCase() : "";
            return appColors[c] || Theme.onLight;
        }
        Connections {
            target: Hyprland
            function onRawEvent(ev) {
                if (["openwindow", "closewindow", "movewindow", "movewindowv2", "changefloatingmode",
                     "activewindowv2", "workspacev2"].includes(ev.name)) refreshWins.restart();
            }
        }
        Timer { id: refreshWins; interval: 120; onTriggered: { Hyprland.refreshToplevels(); island.winTick++ } }
        Component.onCompleted: refreshWins.restart()
        Row {
            id: dots
            anchors.centerIn: parent
            spacing: 8
            Repeater {
                // 99 는 숨긴 팝업(Spotify 등)을 두는 곳이라 빼고, 특수 작업공간(음수)도 뺀다
                model: Hyprland.workspaces.values.filter(w => w.id > 0 && w.id < 99).sort((a, b) => a.id - b.id)
                Rectangle {
                    required property var modelData
                    readonly property bool on: modelData.id === island.active
                    // 2026-11-20 마스터: 지금 층 알약을 키우고, 안에 그 층의 창 수만큼 작은 점 + 선택한 창 위치
                    // (검은 섬 알약 높이 32는 그대로). 창 순서는 왼쪽→오른쪽 x 좌표, 떠 있는 창은 뺀다.
                    readonly property var wins: {
                        island.winTick;
                        return Hyprland.toplevels.values
                            .filter(t => t.workspace && t.workspace.id === modelData.id
                                         && t.lastIpcObject && t.lastIpcObject.floating === false)
                            .sort((a, b) => (a.lastIpcObject.at || [0])[0] - (b.lastIpcObject.at || [0])[0]);
                    }
                    anchors.verticalCenter: parent.verticalCenter
                    width: on ? Math.max(28, winDots.implicitWidth + 14) : 8
                    height: on ? 16 : 8
                    radius: height / 2
                    color: on ? Theme.text : "#5a5a56"
                    Behavior on height { SpringAnimation { spring: 5; damping: 0.25; epsilon: 0.25 } }
                    Row {
                        id: winDots
                        anchors.centerIn: parent
                        spacing: 4
                        opacity: parent.on ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                        Repeater {
                            model: parent.parent.on ? parent.parent.wins : []
                            Rectangle {
                                required property var modelData
                                readonly property bool sel: Hyprland.activeToplevel === modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: sel ? 12 : 6
                                height: 6
                                radius: 3
                                color: sel ? island.appColor(modelData) : "#a3a199"
                                Behavior on width { SpringAnimation { spring: 5; damping: 0.25; epsilon: 0.25 } }
                                Behavior on color { ColorAnimation { duration: Theme.fast } }
                            }
                        }
                    }
                    // 지금 층 막대가 쭉 늘어났다가 살짝 되돌아오는 스프링, 새 층 점은 톡 튀어나옴
                    scale: 0
                    Component.onCompleted: scale = 1
                    Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                    Behavior on width { SpringAnimation { spring: 5; damping: 0.25; epsilon: 0.25 } }
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }
            }
        }
    }

    // ================= 오른쪽: 트레이 서랍 + 시계 =================
    Item {
        id: right
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: statusDrawer.width + trayDrawer.width + aiDrawer.width + clock.width
        height: 32
        HoverHandler { id: rightHover }

        // 시스템 상태 알약 (scripts/sys-status, 15초마다)
        Item {
            id: statusDrawer
            anchors.right: trayDrawer.left
            height: 32
            readonly property bool alert: sys.alerts.length > 0
            readonly property bool open: bar.rightNear || Quickshell.env("MIKU_BAR_OPEN") === "1"
            width: (alert || open) && sys.detail !== "" ? statusPill.width + bar.gap : 0
            clip: true
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Pill {
                id: statusPill
                hoverable: false
                anchors.right: parent.right
                anchors.rightMargin: bar.gap
                width: statusRow.implicitWidth + 28
                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 8
                    Rectangle {
                        visible: statusDrawer.alert
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8; height: 8; radius: 4
                        readonly property string lv: sys.alerts.some(a => a.level === "red") ? "red"
                                                   : sys.alerts.some(a => a.level === "yellow") ? "yellow" : "info"
                        color: lv === "red" ? "#f38ba8" : lv === "yellow" ? "#f9e2af" : "#94e2d5"
                        SequentialAnimation on opacity {
                            running: statusDrawer.alert; loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                    // 경고만 보일 때: 경고 글자 한 줄
                    Text {
                        visible: !(statusDrawer.open || !statusDrawer.alert)
                        anchors.verticalCenter: parent.verticalCenter
                        text: sys.alerts.map(a => a.text).join(" · ")
                        color: Theme.text
                        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                    }
                    // 펼쳤을 때: 온도는 단계별 색 (초록 정상 · 노랑 따뜻 · 주황 뜨거움 · 빨강 위험), 나머지는 흰 글자
                    Repeater {
                        model: statusDrawer.open || !statusDrawer.alert ? sys.parts : []
                        Row {
                            required property var modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0
                            Text {
                                visible: index > 0
                                text: " · "
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                            }
                            Text {
                                text: modelData.text
                                readonly property string lv: modelData.level || ""
                                color: lv === "crit" ? "#f38ba8" : lv === "hot" ? "#fab387" : lv === "warm" ? "#f9e2af" : lv === "ok" ? "#a6e3a1" : Theme.text
                                Behavior on color { ColorAnimation { duration: Theme.base } }
                                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: trayDrawer
            anchors.right: aiDrawer.left
            height: 32
            readonly property bool any: SystemTray.items.values.length > 0
            // 트레이 메뉴가 열려 있는 동안에는 마우스가 메뉴로 옮겨 가도 서랍을 닫지 않는다
            width: (bar.rightNear || bar.trayMenuOpen || Quickshell.env("MIKU_BAR_OPEN") === "1") && any ? trayPill.width + bar.gap : 0
            clip: true
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Pill {
                id: trayPill
                hoverable: false
                anchors.right: parent.right
                anchors.rightMargin: bar.gap
                width: trayRow.implicitWidth + 24
                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 8
                    Repeater {
                        model: SystemTray.items
                        IconImage {
                            id: ti
                            required property var modelData
                            source: modelData.icon
                            implicitSize: 16
                            // 우클릭 메뉴: 아이콘 바로 아래에 붙여 연다 (열림/닫힘을 알아야 서랍을 붙잡아 둘 수 있어서 display() 대신 씀)
                            QsMenuAnchor {
                                id: menuAnchor
                                menu: ti.modelData.menu
                                anchor.item: ti
                                anchor.edges: Edges.Bottom
                                anchor.gravity: Edges.Bottom
                                anchor.margins.top: 10
                                onOpened: bar.trayMenuOpen = true
                                onClosed: bar.trayMenuOpen = false
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    const m = ti.modelData;
                                    // 스토브(Wine 트레이, 제목 STOVE)는 왼쪽 클릭 = 강제종료 (마스터 요청 2026-11-26)
                                    if (mouse.button === Qt.LeftButton && (m.title || "").toUpperCase() === "STOVE") {
                                        bar.run([Quickshell.env("HOME") + "/.local/bin/stove-kill"]); return;
                                    }
                                    if (mouse.button === Qt.LeftButton && !m.onlyMenu) { m.activate(); return; }
                                    if (m.hasMenu) menuAnchor.open();
                                }
                            }
                        }
                    }
                }
            }
        }

        // AI 사용량 알약 (scripts/ai-usage, 30초마다, 2026-12-05 마스터 A안 → 막대안)
        //   남은 양만큼 줄어드는 길이 고정 홈(36px) 막대, 색만 단계색(쓴 % 기준). 90% 넘은 쪽만 숫자.
        //   마우스 올림 표시는 없앴다(12-07 마스터 '지금 호버링 기능 없애고'). 클릭하면 전체 계정 패널(시안 대기).
        Item {
            id: aiDrawer
            anchors.right: clock.left
            height: 32
            width: ai.items.length > 0 ? aiPill.width + bar.gap : 0
            clip: true
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Pill {
                id: aiPill
                hoverable: true
                onClicked: aiAcc.toggle()
                anchors.right: parent.right
                anchors.rightMargin: bar.gap
                width: aiRow.implicitWidth + 28
                Row {
                    id: aiRow
                    anchors.centerIn: parent
                    spacing: 14
                    Repeater {
                        model: ai.items
                        Row {
                            id: aiItem
                            required property var modelData
                            readonly property var pct: modelData.pct
                            readonly property color lv: modelData.level === "green" ? "#a6e3a1"
                                                      : modelData.level === "blue" ? "#89b4fa"
                                                      : modelData.level === "peach" ? "#fab387"
                                                      : modelData.level === "red" ? Theme.red : Theme.dim
                            spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: aiItem.modelData.name
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Rectangle {   // 길이 고정 홈
                                visible: aiItem.pct !== null
                                anchors.verticalCenter: parent.verticalCenter
                                width: 36; height: 6; radius: 3
                                color: Theme.raised
                                Rectangle {   // 남은 양
                                    readonly property real rest: aiItem.pct === null ? 0 : 36 * Math.max(0, 100 - aiItem.pct) / 100
                                    visible: rest >= 1
                                    width: Math.max(6, rest); height: 6; radius: 3
                                    color: aiItem.lv
                                }
                                Icon {   // 다 찼을 때(100%): 숫자 대신 홈 가운데 빨간 X (12-05 마스터)
                                    visible: aiItem.pct !== null && aiItem.pct >= 100
                                    anchors.centerIn: parent
                                    size: 16
                                    text: "close"
                                    color: Theme.red
                                    font.variableAxes: { "FILL": 1, "wght": 700, "opsz": 20 }
                                }
                            }
                            Text {   // 90% 넘었을 때만 숫자, 값을 못 읽으면 '?'
                                visible: aiItem.pct === null || (aiItem.pct > 90 && aiItem.pct < 100)
                                anchors.verticalCenter: parent.verticalCenter
                                text: aiItem.pct === null ? "?" : aiItem.pct + "%"
                                color: aiItem.pct === null ? Theme.dim : aiItem.lv
                                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }
        }

        // 클릭하면 로그인한 전체 계정 사용량 패널 (2026-12-07 마스터 '알약 클릭하면 로그인한 전체 계정 사용량', 시안5)
        //   scripts/ai-accounts.py: 미쿠 프로필 계정 풀(Claude·Codex)을 계정마다 읽기 전용으로 조회, 2분 캐시(429 방지).
        //   지금 쓰는 계정은 초록 점 + 밝은 글자. 바깥을 누르거나 알약을 다시 누르면 닫힘.
        PopupWindow {
            id: aiPanel
            // 알약 오른쪽 아래 모서리에서 8px 아래에 붙인다(anchor.margins.top 은 간격이 안 생겼음, 12-08 마스터 '위쪽 여백이 없어')
            anchor.item: aiPill
            anchor.rect.x: aiPill.width
            anchor.rect.y: aiPill.height + 8
            anchor.rect.width: 1
            anchor.rect.height: 1
            anchor.edges: Edges.Top | Edges.Left
            anchor.gravity: Edges.Bottom | Edges.Left
            visible: aiAcc.open
            color: "transparent"
            implicitWidth: 410   // 12-27 이름 칸 넓힘(380→410)
            implicitHeight: aiCol.implicitHeight + 32
            HyprlandFocusGrab {
                windows: [aiPanel]
                active: aiPanel.visible
                onCleared: if (!Quickshell.env("MIKU_AI_OPEN")) aiAcc.open = false   // 시험 띄우기 중에는 안 닫음
            }
            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Theme.bgDeep
                Column {
                    id: aiCol
                    x: 18; y: 16
                    width: parent.width - 36
                    spacing: 8
                    Text {
                        text: "AI 사용량"
                        color: Theme.text
                        font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                    }
                    Text {
                        visible: aiAcc.list.length === 0
                        text: aiAccProc.running ? "불러오는 중…" : "계정 정보를 못 읽었어요"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: ["Claude", "Codex"]
                        Column {
                            id: provCol
                            required property string modelData
                            readonly property var rows: aiAcc.list.filter(a => a.provider === modelData)
                            visible: rows.length > 0
                            spacing: 8
                            topPadding: 2
                            Text {
                                text: provCol.modelData
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold
                            }
                            Repeater {
                                model: provCol.rows
                                Item {
                                    id: accRow
                                    required property var modelData
                                    readonly property var pct: modelData.pct
                                    // Claude 5시간(세션) 칸 (12-27 마스터 '세션 사용량도 보여줘'), Codex는 API가 주간만 줌
                                    readonly property var spct: modelData.session_pct === undefined ? null : modelData.session_pct
                                    function lvOf(p) {
                                        return p === null ? Theme.dim : p < 30 ? "#a6e3a1" : p < 60 ? "#89b4fa" : p < 85 ? "#fab387" : Theme.red
                                    }
                                    readonly property color lv: modelData.level === "green" ? "#a6e3a1"
                                                              : modelData.level === "blue" ? "#89b4fa"
                                                              : modelData.level === "peach" ? "#fab387"
                                                              : modelData.level === "red" ? Theme.red : Theme.dim
                                    // 이름 칸 120px (12-27: wormwordwork 같은 긴 이름이 막대와 겹쳤음), 넘치면 … 처리
                                    readonly property int barX: 134
                                    width: aiCol.width; height: spct === null ? 20 : 46
                                    Rectangle {   // 지금 쓰는 계정 표시
                                        visible: accRow.modelData.active
                                        x: 0; y: 6.5
                                        width: 7; height: 7; radius: 3.5
                                        color: "#a6e3a1"
                                    }
                                    Text {
                                        x: 14; y: 0; height: 20
                                        width: accRow.barX - 14 - 10
                                        elide: Text.ElideRight
                                        verticalAlignment: Text.AlignVCenter
                                        text: accRow.modelData.name
                                        color: accRow.modelData.active ? Theme.text : Theme.dim
                                        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
                                    }
                                    Repeater {   // 0번 줄 = 주간, 1번 줄 = 세션(있을 때만)
                                        model: accRow.spct === null ? 1 : 2
                                        Item {
                                            id: line
                                            required property int index
                                            readonly property bool ses: index === 1
                                            readonly property var p: ses ? accRow.spct : accRow.pct
                                            readonly property color c: ses ? accRow.lvOf(accRow.spct) : accRow.lv
                                            x: 0; y: ses ? 26 : 0
                                            width: accRow.width; height: 20
                                            Text {   // 세션 줄 이름 칸
                                                visible: line.ses
                                                x: 14; anchors.verticalCenter: parent.verticalCenter
                                                text: "5시간 세션"
                                                color: Theme.dim
                                                font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                                            }
                                            Rectangle {   // 길이 고정 홈 + 남은 양
                                                x: accRow.barX; anchors.verticalCenter: parent.verticalCenter
                                                width: 60; height: 6; radius: 3
                                                color: Theme.raised
                                                Rectangle {
                                                    readonly property real rest: line.p === null ? 0 : 60 * Math.max(0, 100 - line.p) / 100
                                                    visible: rest >= 1
                                                    width: Math.max(6, rest); height: 6; radius: 3
                                                    color: line.c
                                                }
                                            }
                                            Text {
                                                x: accRow.barX + 70; anchors.verticalCenter: parent.verticalCenter
                                                text: line.p === null ? "?" : line.p + "%"
                                                color: line.p === null ? Theme.dim : line.c
                                                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                                                font.features: { "tnum": 1 }
                                            }
                                            Text {
                                                x: accRow.barX + 120; anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - x
                                                elide: Text.ElideRight
                                                text: line.ses ? (accRow.modelData.session_left || "")
                                                               : accRow.modelData.left + (accRow.modelData.note ? " · " + accRow.modelData.note : "")
                                                color: Theme.dim
                                                font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                                                font.features: { "tnum": 1 }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Pill {
            id: clock
            anchors.right: parent.right
            width: clockText.implicitWidth + 26
            onClicked: if (bar.controlCenter) bar.controlCenter.toggle()
            Text {
                id: clockText
                anchors.centerIn: parent
                text: Qt.formatTime(clockTimer.now, "HH:mm")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
                font.weight: Font.Black
                font.letterSpacing: 0.6
                font.features: { "tnum": 1 }
                // Pretendard 는 900 이 가장 굵다. 같은 색 외곽선 한 겹으로 waybar 때처럼 더 두껍게
                style: Text.Outline
                styleColor: Qt.rgba(250 / 255, 249 / 255, 245 / 255, 0.55)
            }
            Timer {
                id: clockTimer
                property date now: new Date()
                interval: 1000
                repeat: true
                running: true
                onTriggered: now = new Date()
            }
        }
    }

    // ================= 데이터 =================
    // cava 막대 (설정 ~/.config/cava/miku-shell.conf: 20칸, 0~7)
    QtObject {
        id: cava
        property var levels: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        property int shift: 0
        readonly property var ring: ["#f5e0dc", "#f2cdcd", "#f5c2e7", "#cba6f7", "#f38ba8", "#eba0ac", "#fab387",
                                     "#f9e2af", "#a6e3a1", "#94e2d5", "#89dceb", "#74c7ec", "#89b4fa", "#b4befe"]
    }
    Timer { interval: 400; repeat: true; running: true; onTriggered: cava.shift++ }
    Process {
        running: true
        command: ["cava", "-p", bar.home + "/.config/cava/miku-shell.conf"]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(x => x !== "").map(x => parseInt(x));
                if (v.length) cava.levels = v;
            }
        }
    }

    // AI 사용량 (scripts/ai-usage: Claude·Codex 주간, 대시보드 서버 값 + 코덱스 소진 대체)
    QtObject {
        id: ai
        property var items: []
    }
    Process {
        id: aiProc
        command: [bar.dir + "/scripts/ai-usage"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const j = JSON.parse(text); ai.items = j.items || [] } catch (e) {}
            }
        }
    }
    Timer { interval: 30000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!aiProc.running) aiProc.running = true }

    // 전체 계정 사용량 (클릭 패널용, scripts/ai-accounts.py — hermes 내장 파이썬으로 실행, 열려 있는 동안 1분마다)
    QtObject {
        id: aiAcc
        property bool open: false
        property var list: []
        function toggle() { open = !open; if (open && !aiAccProc.running) aiAccProc.running = true }
        // 시험: MIKU_AI_OPEN=<화면 이름>이면 그 화면의 바에서만 처음부터 연다(헤드리스 화면 찍기용)
        Component.onCompleted: if (bar.screen && Quickshell.env("MIKU_AI_OPEN") === bar.screen.name) toggle()
    }
    Process {
        id: aiAccProc
        command: [bar.dir + "/scripts/ai-accounts"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const j = JSON.parse(text); aiAcc.list = j.accounts || [] } catch (e) {}
            }
        }
    }
    Timer { interval: 60000; repeat: true; running: aiAcc.open; onTriggered: if (!aiAccProc.running) aiAccProc.running = true }

    // 시스템 상태 (scripts/sys-status: 온도·iCloud 백업·인증 남은 날)
    QtObject {
        id: sys
        property var alerts: []
        property string detail: ""
        property var parts: []
    }
    Process {
        id: sysProc
        command: [bar.dir + "/scripts/sys-status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const j = JSON.parse(text); sys.alerts = j.alerts || []; sys.detail = j.detail || ""; sys.parts = j.parts || [] } catch (e) {}
            }
        }
    }
    Timer { interval: 15000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!sysProc.running) sysProc.running = true }

    // 가사 (scripts/lyrics-feed. 시험할 때는 MIKU_LYRICS_CMD 로 바꿀 수 있음)
    //   고른 음악 앱(music-app player)의 곡을 따라간다 (2026-11-24)
    QtObject {
        id: lyrics
        property bool show: false
        property string info: ""
        property string line: ""
        property bool hasLyrics: false
    }
    Process {
        running: true
        command: Quickshell.env("MIKU_LYRICS_CMD") ? ["sh", "-c", Quickshell.env("MIKU_LYRICS_CMD")]
                                                   : [bar.dir + "/scripts/lyrics-feed"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const o = JSON.parse(line);
                    lyrics.show = o.show;
                    lyrics.info = o.info;
                    lyrics.line = o.line;
                    lyrics.hasLyrics = o.lyrics;
                } catch (e) {}
            }
        }
    }
}
