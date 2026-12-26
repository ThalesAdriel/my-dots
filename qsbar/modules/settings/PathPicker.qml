import QtQuick
import Quickshell.Io

// The first of these files that can be read, the way the lock and login screens look for their pictures.
Process {
    id: root

    property var candidates: []
    property string result: ""

    command: ["sh", "-c", "for f in \"$@\"; do [ -r \"$f\" ] && { printf %s \"$f\"; exit 0; }; done", "qsbar"].concat(root.candidates)

    stdout: StdioCollector {
        id: sink

        onStreamFinished: root.result = sink.text
    }

    onCandidatesChanged: Qt.callLater(root.probe)

    function probe(): void {
        root.running = false;
        root.running = true;
    }
}
