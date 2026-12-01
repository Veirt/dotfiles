pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

ColumnLayout {
    id: root
    // These are needed on the parent loader
    property bool editing: false
    property bool renderMarkdown: true
    property bool enableMouseSelection: false
    property var segmentContent: ({})
    property var messageData: {}
    property bool done: false
    property bool forceDisableChunkSplitting: false

    property list<string> renderedLatexHashes: []
    property string renderedSegmentContent: ""
    property string shownText: ""
    property bool fadeChunkSplitting: !forceDisableChunkSplitting && !editing && !/\n\|/.test(shownText) && Config.options.sidebar.ai.textFadeIn

    Layout.fillWidth: true

    Timer {
        id: renderTimer
        interval: 1000
        repeat: false
        onTriggered: {
            renderLatex()
            for (const hash of renderedLatexHashes) {
                handleRenderedLatex(hash, true);
            }
        }
    }

    function renderLatex() {
        if (typeof segmentContent !== "string" || segmentContent.length === 0) return;
        // Regex for $...$, $$...$$, \[...\]
        // Note: This is a simple approach and may need refinement for edge cases
        let regex = /(\$\$([\s\S]+?)\$\$)|(\$([^\$]+?)\$)|(\\\[((?:.|\n)+?)\\\])|(\\\(([\s\S]+?)\\\))/g;
        let match;
        while ((match = regex.exec(segmentContent)) !== null) {
            let expression = match[1] || match[2] || match[3] || match[4] || match[5] || match[6] || match[7] || match[8];
            if (expression) {
                Qt.callLater(() => {
                    const [renderHash, isNew] = LatexRenderer.requestRender(expression.trim());
                    if (!renderedLatexHashes.includes(renderHash)) {
                        renderedLatexHashes.push(renderHash);
                    }
                });
            }
        }
    }

    function handleRenderedLatex(hash, force = false) {
        if (renderedLatexHashes.includes(hash) || force) {
            const imagePath = LatexRenderer.renderedImagePaths[hash];
            const markdownImage = `![latex](${imagePath})`;

            const expression = LatexRenderer.processedExpressions[hash];
            renderedSegmentContent = renderedSegmentContent.replace(expression, markdownImage);
        }
    }

    onDoneChanged: {
        renderTimer.restart();
    }
    onEditingChanged: {
        if (!editing) {
            renderLatex()
        } else {
            // console.log("Editing mode enabled", segmentContent)
            root.shownText = segmentContent
        }
    }

    onSegmentContentChanged: {
        // console.log("Segment content changed: " + segmentContent);
        renderedSegmentContent = segmentContent;
        if (!root.editing && root.done && typeof segmentContent === "string" && segmentContent.length > 0) {
            root.renderLatex();
        }
    }

    onRenderedSegmentContentChanged: {
        // console.log("Rendered segment content changed: " + renderedSegmentContent);
        if (renderedSegmentContent) {
            root.shownText = renderedSegmentContent;
        }
    }

    // When something finishes rendering
    // 1. Check if the hash is in the list
    // 2. If it is, replace the expression with the image path
    Connections {
        target: LatexRenderer
        function onRenderFinished(hash, imagePath) {
            const expression = LatexRenderer.processedExpressions[hash];
            // console.log("Render finished: " + hash + " " + expression);
            handleRenderedLatex(hash);
        }
    }

    function syncLines() {
        const nextLines = root.fadeChunkSplitting
            ? root.shownText.split(/\n\n(?= {0,2})|\n(?= {0,2}[-\*])/g).filter(line => line.trim() !== "")
            : [root.shownText];
        for (let i = 0; i < nextLines.length; i++) {
            if (i < linesModel.count) {
                if (linesModel.get(i).lineText !== nextLines[i]) {
                    linesModel.setProperty(i, "lineText", nextLines[i]);
                }
            } else {
                linesModel.append({ lineText: nextLines[i] });
            }
        }
        while (linesModel.count > nextLines.length) {
            linesModel.remove(linesModel.count - 1);
        }
        while (textLinesRepeater.textLineOpacities.length < linesModel.count) {
            textLinesRepeater.textLineOpacities.push((root.messageData?.done ?? true) ? 1 : 0);
        }
        for (let i = 0; i < linesModel.count - 1; i++) {
            if (textLinesRepeater.textLineOpacities[i] !== 1) {
                textLinesRepeater.textLineOpacities[i] = 1;
            }
        }
    }

    onShownTextChanged: syncLines()
    onFadeChunkSplittingChanged: syncLines()
    Component.onCompleted: syncLines()

    spacing: 6
    Repeater {
        id: textLinesRepeater
        property list<real> textLineOpacities: []
        model: ListModel {
            id: linesModel
        }
        delegate: Item {
            id: lineWrapper
            required property int index
            required property string lineText
            readonly property bool useEditable: root.editing || root.enableMouseSelection

            Layout.fillWidth: true
            implicitHeight: useEditable && textAreaLoader.item ? textAreaLoader.item.implicitHeight : readOnlyText.implicitHeight
            visible: opacity > 0
            opacity: fadeChunkSplitting ? (textLinesRepeater.textLineOpacities[index] ?? ((root.messageData?.done ?? true) ? 1 : 0)) : 1

            Connections {
                target: root.messageData ?? null
                function onDoneChanged() {
                    if (root.messageData?.done) {
                        textLinesRepeater.textLineOpacities[lineWrapper.index] = 1
                    }
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                }
            }

            Text {
                id: readOnlyText
                visible: !lineWrapper.useEditable
                anchors.left: parent.left
                anchors.right: parent.right
                renderType: Text.NativeRendering
                font.family: Appearance.font.family.reading
                font.hintingPreference: Font.PreferNoHinting
                font.pixelSize: Appearance.font.pixelSize.normal
                lineHeight: 1.38
                wrapMode: Text.Wrap
                color: root.messageData?.thinking ? Appearance.colors.colSubtext : Appearance.m3colors.m3onSurface
                linkColor: Appearance.colors.colPrimary
                textFormat: root.renderMarkdown ? Text.MarkdownText : Text.PlainText
                text: lineWrapper.lineText

                onLinkActivated: (link) => {
                    Qt.openUrlExternally(link)
                    GlobalStates.sidebarLeftOpen = false
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    hoverEnabled: true
                    cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
            }

            Loader {
                id: textAreaLoader
                active: lineWrapper.useEditable
                visible: active
                anchors.left: parent.left
                anchors.right: parent.right
                sourceComponent: TextArea {
                    id: textArea
                    padding: 0
                    readOnly: !root.editing
                    selectByMouse: lineWrapper.useEditable
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.reading
                    font.hintingPreference: Font.PreferNoHinting
                    font.pixelSize: Appearance.font.pixelSize.normal
                    selectedTextColor: Appearance.m3colors.m3onSecondaryContainer
                    selectionColor: Appearance.colors.colSecondaryContainer
                    wrapMode: TextEdit.Wrap
                    color: root.messageData?.thinking ? Appearance.colors.colSubtext : Appearance.m3colors.m3onSurface
                    palette.link: Appearance.colors.colPrimary
                    textFormat: root.renderMarkdown ? TextEdit.MarkdownText : TextEdit.PlainText
                    text: lineWrapper.lineText

                    onTextChanged: {
                        if (!root.editing) return
                        root.segmentContent = text
                    }

                    onLinkActivated: (link) => {
                        Qt.openUrlExternally(link)
                        GlobalStates.sidebarLeftOpen = false
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        hoverEnabled: true
                        cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
                    }
                }
            }
        }
    }
}
