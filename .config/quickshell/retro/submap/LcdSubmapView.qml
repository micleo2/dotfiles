pragma ComponentBehavior: Bound

import QtQuick
import "../lcd" as Lcd
import "../lcd/text.js" as TextUtil
import ".."

// The submap cheat sheet as a Game & Watch LCD module in the OSD's frame:
// hard offset shadow, outlined bezel, dark face. Inside, a header row with
// the submap's name and one character grid of entries, sorted and flowing
// down each column then on to the next, like `ls`. The trigger key is lit:
// face-coloured text on a solid bar of ink, like the launcher's selected row.
// A coloured letter is not enough, the palette's orange is barely lighter
// than the face. An entry that also takes SHIFT ends in an arrow, and the
// header says what SHIFT does.
Item {
    id: root

    property var entries: []
    property string submapName: ""

    // Entries per column, at least. Fewer means a wider, shorter module;
    // columns get longer when the module would be wider than `maxWidth`.
    property int minPerColumn: 4
    property real maxWidth: Infinity
    // Blank cells between columns.
    property int gap: 2

    readonly property color ink: Config.colors.text
    // The trigger key, on its bar of ink.
    readonly property color key: Config.colors.base

    readonly property var sortedEntries: root.entries.slice().sort((a, b) => String(a.label).localeCompare(String(b.label)))

    // Where the key sits inside the label: a single-character key is
    // matched case-sensitively anywhere (k -> ma[k]era), a longer key only
    // as a case-insensitive prefix ([sh]utdown). Anything else is spelled
    // out ahead of the label ([SUPER+A] apps).
    function splitLabel(key, label) {
        if (key.length === 1) {
            const at = label.indexOf(key);
            if (at >= 0)
                return {
                    pre: label.substring(0, at),
                    key: key,
                    post: label.substring(at + 1)
                };
        } else if (label.toLowerCase().startsWith(key.toLowerCase())) {
            return {
                pre: "",
                key: label.substring(0, key.length),
                post: label.substring(key.length)
            };
        }
        return {
            pre: "",
            key: key,
            post: " " + label
        };
    }

    readonly property string shiftMark: "⇧"
    // "⇧ new": what the marked entries do with SHIFT held.
    readonly property string shiftLegend: {
        const uses = [];
        for (const entry of root.entries) {
            if (entry.shift && uses.indexOf(entry.shift) < 0)
                uses.push(entry.shift);
        }
        return uses.length > 0 ? root.shiftMark + " " + uses.join("/") : "";
    }

    // Every entry placed on the grid in cells: its row, the column's start
    // cell, and the three pieces of its text. Columns are as wide as their
    // longest entry, so a column of short labels does not pay for a long
    // one elsewhere.
    readonly property var layout: {
        const room = (root.maxWidth - 2 * bezel.pad - bezel.shadowOffset) / keyGrid.cellWidth;
        let perColumn = root.minPerColumn;
        let placed = root.place(perColumn);
        while (placed.columns > room && perColumn < root.sortedEntries.length)
            placed = root.place(++perColumn);
        return placed;
    }

    function place(perColumn) {
        const cells = [];
        let x = 0;
        for (let i = 0; i < root.sortedEntries.length; i += perColumn) {
            const group = root.sortedEntries.slice(i, i + perColumn);
            let width = 0;
            for (let r = 0; r < group.length; r++) {
                const part = root.splitLabel(String(group[r].key), String(group[r].label));
                if (group[r].shift)
                    part.post += root.shiftMark;
                cells.push({
                    row: r,
                    x: x,
                    pre: part.pre,
                    key: part.key,
                    post: part.post
                });
                width = Math.max(width, part.pre.length + part.key.length + part.post.length);
            }
            x += width + root.gap;
        }
        return {
            columns: Math.max(1, x - root.gap),
            rows: Math.max(1, Math.min(perColumn, root.sortedEntries.length)),
            cells: cells
        };
    }

    readonly property int columns: root.layout.columns
    readonly property int rows: root.layout.rows
    readonly property string label: TextUtil.fit(root.submapName.toUpperCase(), root.columns)

    implicitWidth: bezel.width + bezel.shadowOffset
    implicitHeight: bezel.height + bezel.shadowOffset

    Lcd.Bezel {
        id: bezel

        Column {
            spacing: 6

            // Row: which submap this is.
            Lcd.CharGrid {
                id: headerGrid

                columns: root.columns
                rows: 1

                Lcd.CellText {
                    grid: headerGrid
                    text: root.label
                    color: root.ink
                }

                Lcd.CellText {
                    grid: headerGrid
                    align: Text.AlignRight
                    text: root.shiftLegend
                    visible: root.label.length + root.shiftLegend.length < root.columns
                    color: root.ink
                }
            }

            // The entries.
            Lcd.CharGrid {
                id: keyGrid

                columns: root.columns
                rows: root.rows

                marks: Repeater {
                    model: root.layout.cells

                    Rectangle {
                        required property var modelData

                        x: (modelData.x + modelData.pre.length) * keyGrid.cellWidth
                        y: keyGrid.rowY(modelData.row)
                        width: modelData.key.length * keyGrid.cellWidth - 1
                        height: keyGrid.cellHeight - 1
                        color: root.ink
                    }
                }

                Repeater {
                    model: root.layout.cells

                    Item {
                        id: entry

                        required property var modelData

                        readonly property int start: modelData.x

                        x: 0
                        y: keyGrid.rowY(modelData.row)
                        width: keyGrid.width
                        height: keyGrid.cellHeight

                        Lcd.CellText {
                            grid: keyGrid
                            col: entry.start
                            text: entry.modelData.pre
                            color: root.ink
                        }

                        Lcd.CellText {
                            grid: keyGrid
                            col: entry.start + entry.modelData.pre.length
                            text: entry.modelData.key
                            color: root.key
                        }

                        Lcd.CellText {
                            grid: keyGrid
                            col: entry.start + entry.modelData.pre.length + entry.modelData.key.length
                            text: entry.modelData.post
                            color: root.ink
                        }
                    }
                }
            }
        }
    }
}
