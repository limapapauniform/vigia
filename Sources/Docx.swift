import Foundation

/// Gera o .docx: Times New Roman 12, espaçamento 1,15,
/// margens normais e time-code no início de cada fala.
enum Docx {
    static func make(_ p: Project, options: ExportOptions = ExportOptions()) -> Data {
        var paragraphs: [String] = [paragraph([(p.name, true)]), paragraph([])]
        for t in Exporter.turns(p, options: options) {
            paragraphs.append(line(time: options.timecodes ? t.start : nil, speaker: t.speaker, text: t.text))
        }

        var zip = ZipWriter()
        zip.add("[Content_Types].xml", Data(contentTypes.utf8))
        zip.add("_rels/.rels", Data(rootRels.utf8))
        zip.add("word/_rels/document.xml.rels", Data(documentRels.utf8))
        zip.add("word/styles.xml", Data(styles.utf8))
        zip.add("word/document.xml", Data(document(paragraphs).utf8))
        return zip.finish()
    }

    private static func line(time: Double?, speaker: String?, text: String) -> String {
        var label = time.map { "[\(timecode($0))]" } ?? ""
        if let speaker { label += (label.isEmpty ? "" : " ") + "\(speaker):" }
        if label.isEmpty { return paragraph([(text, false)]) }
        return paragraph([(label, true), (" " + text, false)])
    }

    private static func paragraph(_ runs: [(String, Bool)]) -> String {
        var xml = "<w:p>"
        for (text, bold) in runs {
            xml += "<w:r>"
            if bold { xml += "<w:rPr><w:b/></w:rPr>" }
            xml += "<w:t xml:space=\"preserve\">\(escape(text))</w:t></w:r>"
        }
        return xml + "</w:p>"
    }

    private static func escape(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for scalar in s.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default:
                if scalar.value < 0x20 && scalar != "\t" { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    private static let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

    private static func document(_ paragraphs: [String]) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="\(ns)"><w:body>\(paragraphs.joined())<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1418" w:right="1701" w:bottom="1418" w:left="1701" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr></w:body></w:document>
        """
    }

    private static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="Times New Roman" w:cs="Times New Roman"/><w:sz w:val="24"/><w:szCs w:val="24"/><w:lang w:val="pt-BR"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style></w:styles>
    """

    private static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>
    """

    private static let rootRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
    """

    private static let documentRels = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
    """
}
