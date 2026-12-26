pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// The languages hypr/hyprland/scripts/screenshot_text.sh can read: what pacman installed and what is downloaded here.
Singleton {
    id: root

    // The small models of tesseract. pacman has the big ones, seven times the size, and asks for the password.
    readonly property string source: "https://github.com/tesseract-ocr/tessdata_fast/raw/4.1.0/"
    readonly property string folder: (Quickshell.env("XDG_DATA_HOME") || Paths.home + "/.local/share") + "/tessdata"
    readonly property string systemFolder: Quickshell.env("TESSDATA_PREFIX") || "/usr/share/tessdata"

    // The name and the size in MB of each one.
    readonly property var catalog: ({
        afr: ["Afrikaans", 2.7],
        sqi: ["Albanian", 1.9],
        amh: ["Amharic", 5.5],
        ara: ["Arabic", 1.4],
        hye: ["Armenian", 3.5],
        asm: ["Assamese", 2.0],
        aze: ["Azerbaijani", 3.5],
        aze_cyrl: ["Azerbaijani (Cyrillic)", 1.9],
        eus: ["Basque", 5.2],
        bel: ["Belarusian", 3.7],
        ben: ["Bengali", 0.9],
        bos: ["Bosnian", 2.5],
        bre: ["Breton", 6.3],
        bul: ["Bulgarian", 1.7],
        mya: ["Burmese", 4.6],
        cat: ["Catalan", 1.1],
        ceb: ["Cebuano", 0.7],
        chr: ["Cherokee", 0.4],
        chi_sim: ["Chinese (Simplified)", 2.5],
        chi_sim_vert: ["Chinese (Simplified, vertical)", 1.9],
        chi_tra: ["Chinese (Traditional)", 2.4],
        chi_tra_vert: ["Chinese (Traditional, vertical)", 1.8],
        cos: ["Corsican", 2.3],
        hrv: ["Croatian", 4.1],
        ces: ["Czech", 3.8],
        dan: ["Danish", 2.6],
        div: ["Dhivehi", 1.8],
        nld: ["Dutch", 6.1],
        dzo: ["Dzongkha", 0.4],
        eng: ["English", 4.1],
        enm: ["English (Middle, 1100-1500)", 3.1],
        epo: ["Esperanto", 4.7],
        est: ["Estonian", 4.5],
        fao: ["Faroese", 3.4],
        fil: ["Filipino", 1.8],
        fin: ["Finnish", 7.9],
        fra: ["French", 1.1],
        frm: ["French (Middle, 1400-1600)", 2.0],
        glg: ["Galician", 2.6],
        kat: ["Georgian", 2.5],
        kat_old: ["Georgian (Old)", 0.4],
        deu: ["German", 1.5],
        frk: ["German (Fraktur)", 6.4],
        ell: ["Greek", 1.4],
        grc: ["Greek (Ancient)", 2.2],
        guj: ["Gujarati", 1.4],
        hat: ["Haitian Creole", 2.0],
        heb: ["Hebrew", 1.0],
        hin: ["Hindi", 1.1],
        hun: ["Hungarian", 5.3],
        isl: ["Icelandic", 2.3],
        ind: ["Indonesian", 1.1],
        iku: ["Inuktitut", 2.8],
        gle: ["Irish", 1.2],
        ita: ["Italian", 2.7],
        ita_old: ["Italian (Old)", 3.3],
        jpn: ["Japanese", 2.5],
        jpn_vert: ["Japanese (vertical)", 3.0],
        jav: ["Javanese", 3.0],
        kan: ["Kannada", 3.6],
        kaz: ["Kazakh", 4.7],
        khm: ["Khmer", 1.4],
        kor: ["Korean", 1.7],
        kor_vert: ["Korean (vertical)", 1.1],
        kmr: ["Kurdish (Kurmanji)", 3.6],
        kir: ["Kyrgyz", 9.9],
        lao: ["Lao", 6.4],
        lat: ["Latin", 3.2],
        lav: ["Latvian", 2.7],
        lit: ["Lithuanian", 3.2],
        ltz: ["Luxembourgish", 2.6],
        mkd: ["Macedonian", 1.6],
        msa: ["Malay", 1.7],
        mal: ["Malayalam", 5.3],
        mlt: ["Maltese", 2.3],
        mri: ["Maori", 0.9],
        mar: ["Marathi", 2.1],
        mon: ["Mongolian", 2.1],
        nep: ["Nepali", 1.0],
        nor: ["Norwegian", 3.6],
        oci: ["Occitan", 6.3],
        ori: ["Odia", 1.5],
        pus: ["Pashto", 1.8],
        fas: ["Persian", 0.4],
        pol: ["Polish", 4.8],
        por: ["Portuguese", 2.0],
        pan: ["Punjabi", 0.5],
        que: ["Quechua", 5.0],
        ron: ["Romanian", 2.4],
        rus: ["Russian", 3.9],
        san: ["Sanskrit", 12.4],
        gla: ["Scottish Gaelic", 3.1],
        srp: ["Serbian", 2.1],
        srp_latn: ["Serbian (Latin)", 3.3],
        snd: ["Sindhi", 1.7],
        sin: ["Sinhala", 1.7],
        slk: ["Slovak", 4.4],
        slv: ["Slovenian", 3.0],
        spa: ["Spanish", 2.3],
        spa_old: ["Spanish (Old)", 2.9],
        sun: ["Sundanese", 1.4],
        swa: ["Swahili", 2.2],
        swe: ["Swedish", 4.2],
        syr: ["Syriac", 2.2],
        tgk: ["Tajik", 2.6],
        tam: ["Tamil", 3.2],
        tat: ["Tatar", 1.1],
        tel: ["Telugu", 2.8],
        tha: ["Thai", 1.1],
        bod: ["Tibetan", 2.0],
        tir: ["Tigrinya", 0.4],
        ton: ["Tongan", 0.9],
        tur: ["Turkish", 4.6],
        ukr: ["Ukrainian", 3.8],
        urd: ["Urdu", 1.4],
        uig: ["Uyghur", 2.8],
        uzb: ["Uzbek", 6.5],
        uzb_cyrl: ["Uzbek (Cyrillic)", 1.6],
        vie: ["Vietnamese", 0.5],
        cym: ["Welsh", 2.2],
        fry: ["Western Frisian", 1.9],
        yid: ["Yiddish", 0.5],
        yor: ["Yoruba", 1.0]
    })

    // Whether tesseract itself is there.
    property bool engine: true

    // { code, own }, where own is one that was downloaded here and can be removed.
    property var installed: []
    readonly property var available: Object.keys(root.catalog).filter(code => !root.installed.some(language => language.code === code))

    // The one downloading and the ones after it.
    property var queue: []
    property real progress: 0
    property string error: ""

    // The name in English and in the language itself, when Qt knows it.
    function nameOf(code: string): string {
        const name = root.catalog[code] ? root.catalog[code][0] : code;
        const own = code.length === 3 ? Qt.locale(code).nativeLanguageName : "";
        return own === "" || own.toLowerCase().indexOf(name.toLowerCase()) !== -1 ? name : name + " · " + own;
    }

    function isOn(code: string): bool {
        return Settings.ocrLanguages.indexOf(code) !== -1;
    }

    function setOn(code: string, on: bool): void {
        const others = Settings.ocrLanguages.filter(other => other !== code);
        Settings.ocrLanguages = on ? others.concat(code) : others;
    }

    function download(code: string): void {
        if (root.queue.indexOf(code) !== -1)
            return;
        root.error = "";
        root.queue = root.queue.concat(code);
        root.next();
    }

    function next(): void {
        if (downloader.running || root.queue.length === 0)
            return;
        root.progress = 0;
        downloader.running = true;
    }

    function remove(code: string): void {
        root.setOn(code, false);
        remover.exec(["rm", "-f", root.folder + "/" + code + ".traineddata"]);
    }

    function scan(): void {
        scanner.running = true;
    }

    Process {
        id: scanner

        command: [
            "sh", "-c",
            'command -v tesseract >/dev/null && echo engine\n' +
            'for file in "$1"/*.traineddata "$2"/*.traineddata; do\n' +
            '  [ -e "$file" ] || continue\n' +
            '  code=${file##*/}\n' +
            '  [ "${file%/*}" = "$1" ] && echo "own ${code%.*}" || echo "system ${code%.*}"\n' +
            'done',
            "sh", root.folder, root.systemFolder
        ]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                const found = [];
                for (const line of lines) {
                    const [place, code] = line.split(" ");
                    // Those two are for the angle of the page and for formulas.
                    if (code && code !== "osd" && code !== "equ" && !found.some(language => language.code === code))
                        found.push({ code: code, own: place === "own" });
                }
                root.engine = lines[0] === "engine";
                root.installed = found.sort((a, b) => root.nameOf(a.code).localeCompare(root.nameOf(b.code)));
            }
        }
    }

    Process {
        id: remover

        onExited: root.scan()
    }

    Process {
        id: downloader

        readonly property string code: root.queue[0] || ""

        command: [
            "sh", "-c",
            'part=$1/.$2.part\n' +
            'mkdir -p "$1" && curl -fL --progress-bar --connect-timeout 10 --speed-limit 1 --speed-time 20 -o "$part" "$3$2.traineddata" && mv "$part" "$1/$2.traineddata" && exit\n' +
            'rm -f "$part"\n' +
            'exit 1',
            "sh", root.folder, downloader.code, root.source
        ]

        stderr: SplitParser {
            splitMarker: "\r"
            onRead: data => {
                const percent = data.match(/([\d.]+)%/);
                if (percent)
                    root.progress = percent[1] / 100;
            }
        }

        onExited: exitCode => {
            if (exitCode === 0)
                root.setOn(downloader.code, true);
            else
                root.error = "Could not download " + root.catalog[downloader.code][0] + ". Check the connection and try again.";
            root.queue = root.queue.slice(1);
            root.scan();
            Qt.callLater(root.next);
        }
    }
}
