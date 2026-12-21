// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 the smddb project authors

import Foundation

#if canImport(FoundationXML)
import FoundationXML
#endif

/// A container as the data repository keeps it: one XML document, rooted at `<container>`, with
/// the shape of the sidecar's element and none of a library's own facts in it.
///
/// Read against an `.smd` the differences are exactly the ones `ContainerDatabase.md` lists:
/// the id is the database's, not a path-relative slug; a child is `container="<id>"` where the
/// sidecar has `smd="<path>"`; `<externalRef provider="…" value="…"/>` stands where the sidecar
/// has an `nfo` pointer; and there are no `<presentation>` elements, because which file holds a
/// thing is a library's fact, not the database's. Everything else — titles, alternatives,
/// features, sequences, items, refs, extras — is spelled as the sidecar spells it, so the `.smd`
/// writer is a projection and not a translation.
///
/// The id is both the file's name and its root attribute. That is the format's usual trade —
/// duplicate for legibility, verify mechanically — and the reader refuses a file whose two
/// disagree.
///
/// Every container can be written and read back. The values the reader would refuse — an
/// unchecked id, an empty title, a child without a container — cannot be built, so the writer does
/// not check. It drops from every other string the characters XML 1.0 cannot carry, since no
/// escape can write them, and folds line ends and attribute whitespace itself (see `XMLText`). The
/// bytes are `XMLWriter`'s, not Foundation's, so they are the same whichever platform wrote them.
public enum ContainerFile {
    /// The format this reads and writes. A file with a higher number is refused rather than
    /// half-read.
    public static let format = 1

    public static let fileExtension = "xml"

    public static func fileName(for id: ContainerID) -> String {
        "\(id.value).\(fileExtension)"
    }

    // MARK: - Writing

    public static func data(for container: Container) -> Data {
        let root = XMLElement(name: "container")
        root.set("format", String(format))
        root.set("id", container.id.value)
        root.set("type", container.type.rawValue)
        if !container.listed { root.set("listed", "false") }
        root.addText("title", container.title.rawValue)
        if let year = container.year {
            let element = XMLElement(name: "year", stringValue: String(year))
            if container.yearInTitle { element.set("inTitle", "true") }
            root.addChild(element)
        }
        root.addText("premiered", container.premiered?.description)
        root.addText("typeLabel", container.typeLabel)
        root.addText("outline", container.outline)
        root.addExternalRefs(container.externalRefs)
        root.addParticipants("cast", container.cast)
        root.addParticipants("crew", container.crew)

        if let alternatives = alternativesElement(container) { root.addChild(alternatives) }
        if let features = featuresElement(container) { root.addChild(features) }

        for sequence in container.sequences {
            let element = XMLElement(name: "sequence")
            element.set("id", sequence.id)
            if sequence.exploded != .never { element.set("exploded", sequence.exploded.rawValue) }
            for item in sequence.items { element.addChild(itemElement(item)) }
            root.addChild(element)
        }

        if !container.extras.isEmpty || container.extrasAnchor != nil {
            let element = XMLElement(name: "extras")
            element.set("anchor", container.extrasAnchor)
            for item in container.extras { element.addChild(itemElement(item)) }
            root.addChild(element)
        }

        return XMLWriter.data(for: XMLDocument(rootElement: root))
    }

    private static func itemElement(_ entry: Entry) -> XMLElement {
        let element = XMLElement(name: "item")
        switch entry {
        case .ref(let ref):
            element.set("ref", ref.container.map { "\($0.value)#\(ref.item)" } ?? ref.item.value)
        case .leaf(let leaf):
            element.set("type", leaf.type.rawValue)
            element.set("id", leaf.id.value)
            if leaf.optional { element.set("optional", "true") }
            element.addText("title", leaf.title)
            element.addText("outline", leaf.outline)
            element.addExternalRefs(leaf.externalRefs)
        case .child(let child):
            element.set("type", "container")
            element.set("id", child.id.value)
            if child.optional { element.set("optional", "true") }
            element.set("container", child.container.value)
            element.addText("title", child.title)
            element.addText("outline", child.outline)
            element.addExternalRefs(child.externalRefs)
        }
        return element
    }

    // MARK: - Reading

    /// Reads a container document. `expecting` is the id the file's name carries, when it has one;
    /// a document whose root disagrees with it is refused.
    public static func container(from data: Data, expecting expected: ContainerID? = nil) throws -> Container {
        let document = try document(from: data)
        guard let root = document.rootElement(), root.name == "container" else {
            throw ContainerFileError.notAContainer
        }
        let format = try root.integer("format")
        guard format <= Self.format else { throw ContainerFileError.unsupportedFormat(format) }
        guard let id = ContainerID(try root.required("id")) else {
            throw ContainerFileError.invalidValue(element: "container", attribute: "id", value: try root.required("id"))
        }
        if let expected, expected != id {
            throw ContainerFileError.idMismatch(file: expected, document: id)
        }
        let typeValue = try root.required("type")
        guard let type = ContainerType(rawValue: typeValue) else {
            throw ContainerFileError.invalidValue(element: "container", attribute: "type", value: typeValue)
        }

        let titleText = try root.requiredText("title")
        guard let title = Title(titleText) else {
            throw ContainerFileError.invalidText(element: "title", value: titleText)
        }
        var container = Container(
            id: id,
            type: type,
            typeLabel: root.text("typeLabel"),
            title: title,
            outline: root.text("outline"),
            listed: try root.bool("listed") ?? true,
            externalRefs: try root.externalRefs()
        )
        if let yearElement = root.child("year") {
            let text = yearElement.stringValue ?? ""
            guard let year = Int(text) else {
                throw ContainerFileError.invalidText(element: "year", value: text)
            }
            container.year = year
            container.yearInTitle = try yearElement.bool("inTitle") ?? false
        }
        container.premiered = try premiered(root)
        container.cast = try root.child("cast")?.participants() ?? []
        container.crew = try root.child("crew")?.participants() ?? []

        if let alternatives = root.child("alternatives") {
            container.defaultAlternative = alternatives.attribute("default")
            container.alternatives = try alternatives.elements(forName: "alternative").map(alternative)
        }

        if let features = root.child("features") {
            container.features = try features.elements(forName: "feature").map(feature)
        }

        container.sequences = try root.elements(forName: "sequence").map(sequence)

        if let extras = root.child("extras") {
            container.extrasAnchor = extras.attribute("anchor")
            container.extras = try extras.elements(forName: "item").map(item)
        }

        return container
    }

    /// The document, once the bytes are known to be well-formed XML.
    private static func document(from data: Data) throws -> XMLDocument {
        // Zero bytes before anything parses them: a write cut short, not a document. On Linux the
        // event parser calls them well-formed and the document parser then crashes on them, so
        // the check below cannot be the one that refuses them.
        guard !data.isEmpty else { throw ContainerFileError.malformed("the document is empty") }
        // Well-formedness first, through the event parser. The document parser on Linux is
        // libxml2 in recovery mode: a truncated file comes back as a document with the tags
        // closed for it, which is not what was written and must not be read as if it were. The
        // event parser notices on both platforms, but reports it differently — a false return
        // on Darwin, a true return with `parserError` set on Linux — so both are checked.
        let parser = XMLParser(data: data)
        let parsed = parser.parse()
        if let error = parser.parserError {
            throw ContainerFileError.malformed(error.localizedDescription)
        }
        guard parsed else { throw ContainerFileError.malformed("not well-formed XML") }
        do {
            return try XMLDocument(data: data, options: [])
        } catch {
            throw ContainerFileError.malformed(error.localizedDescription)
        }
    }

    private static func sequence(_ element: XMLElement) throws -> Sequence {
        var sequence = Sequence(id: element.attribute("id"))
        if let exploded = element.attribute("exploded") {
            guard let value = Exploded(rawValue: exploded) else {
                throw ContainerFileError.invalidValue(element: "sequence", attribute: "exploded", value: exploded)
            }
            sequence.exploded = value
        }
        sequence.items = try element.elements(forName: "item").map(item)
        return sequence
    }

    private static func item(_ element: XMLElement) throws -> Entry {
        if let ref = element.attribute("ref") {
            guard element.attribute("id") == nil, element.attribute("type") == nil else {
                throw ContainerFileError.refWithIdentity(ref)
            }
            let parts = ref.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 {
                guard let container = ContainerID(String(parts[0])), let item = ItemID(String(parts[1])) else {
                    throw ContainerFileError.invalidValue(element: "item", attribute: "ref", value: ref)
                }
                return .ref(EntryRef(container: container, item: item))
            }
            guard let item = ItemID(ref) else {
                throw ContainerFileError.invalidValue(element: "item", attribute: "ref", value: ref)
            }
            return .ref(EntryRef(item: item))
        }
        let typeValue = try element.required("type")
        let idValue = try element.required("id")
        guard let id = ItemID(idValue) else {
            throw ContainerFileError.invalidValue(element: "item", attribute: "id", value: idValue)
        }
        let optional = try element.bool("optional") ?? false
        let title = element.text("title")
        let outline = element.text("outline")
        let externalRefs = try element.externalRefs()
        let childValue = element.attribute("container")
        // `container` is the one type that is not a leaf's: it is the child case, and the only
        // one that names a container.
        guard let type = EntryType(rawValue: typeValue) else {
            guard let childValue else {
                throw ContainerFileError.missingAttribute(element: "item", attribute: "container")
            }
            guard let child = ContainerID(childValue) else {
                throw ContainerFileError.invalidValue(element: "item", attribute: "container", value: childValue)
            }
            return .child(
                Entry.Child(
                    id: id,
                    container: child,
                    optional: optional,
                    title: title,
                    outline: outline,
                    externalRefs: externalRefs
                )
            )
        }
        if let childValue {
            throw ContainerFileError.invalidValue(element: "item", attribute: "container", value: childValue)
        }
        return .leaf(
            Entry.Leaf(
                id: id,
                type: type,
                optional: optional,
                title: title,
                outline: outline,
                externalRefs: externalRefs
            )
        )
    }
}

public enum ContainerFileError: Error, Equatable, LocalizedError {
    case malformed(String)
    case notAContainer
    case unsupportedFormat(Int)
    case missingAttribute(element: String, attribute: String)
    case missingElement(element: String, child: String)
    case invalidValue(element: String, attribute: String, value: String)
    case invalidText(element: String, value: String)
    case idMismatch(file: ContainerID, document: ContainerID)
    case refWithIdentity(String)

    public var errorDescription: String? {
        switch self {
        case .malformed(let detail): "Not well-formed XML: \(detail)"
        case .notAContainer: "The document is not rooted at <container>"
        case .unsupportedFormat(let format):
            "Container format \(format) is newer than this reader (format \(ContainerFile.format))"
        case .missingAttribute(let element, let attribute): "<\(element)> has no \(attribute) attribute"
        case .missingElement(let element, let child): "<\(element)> has no <\(child)>"
        case .invalidValue(let element, let attribute, let value):
            "<\(element) \(attribute)=\"\(value)\"> is not a valid \(attribute)"
        case .invalidText(let element, let value): "<\(element)>\(value)</\(element)> is not a valid \(element)"
        case .idMismatch(let file, let document): "The file is named \(file) but its <container> says \(document)"
        case .refWithIdentity(let ref): "<item ref=\"\(ref)\"> also carries an id or a type; a ref has neither"
        }
    }
}

// MARK: - Alternatives, features and participants

extension ContainerFile {
    fileprivate static func alternativesElement(_ container: Container) -> XMLElement? {
        guard !container.alternatives.isEmpty else { return nil }
        let alternatives = XMLElement(name: "alternatives")
        alternatives.set("default", container.defaultAlternative)
        for alternative in container.alternatives {
            let element = XMLElement(name: "alternative")
            element.set("id", alternative.id)
            element.set("sequence", alternative.sequence)
            element.addText("title", alternative.title)
            element.addText("outline", alternative.outline)
            alternatives.addChild(element)
        }
        return alternatives
    }

    fileprivate static func featuresElement(_ container: Container) -> XMLElement? {
        guard !container.features.isEmpty else { return nil }
        let features = XMLElement(name: "features")
        for feature in container.features {
            let element = XMLElement(name: "feature")
            element.set("id", feature.id)
            element.set("type", feature.type.rawValue)
            element.addText("title", feature.title)
            for participant in feature.participants { element.addChild(participantElement(participant)) }
            features.addChild(element)
        }
        return features
    }

    fileprivate static func participantElement(_ participant: Participant) -> XMLElement {
        let element = XMLElement(name: "participant")
        element.set("name", participant.name)
        for role in participant.roles { element.addText("role", role) }
        element.addExternalRefs(participant.externalRefs)
        return element
    }

    fileprivate static func alternative(_ element: XMLElement) throws -> Alternative {
        Alternative(
            id: try element.required("id"),
            sequence: try element.required("sequence"),
            title: element.text("title"),
            outline: element.text("outline")
        )
    }

    fileprivate static func premiered(_ root: XMLElement) throws -> CalendarDate? {
        guard let text = root.text("premiered") else { return nil }
        guard let premiered = CalendarDate(text) else {
            throw ContainerFileError.invalidText(element: "premiered", value: text)
        }
        return premiered
    }

    fileprivate static func feature(_ element: XMLElement) throws -> Feature {
        Feature(
            id: try element.required("id"),
            type: FeatureType(rawValue: try element.required("type")),
            title: element.text("title"),
            participants: try element.participants()
        )
    }
}

// MARK: - XML helpers

extension XMLElement {
    fileprivate func set(_ name: String, _ value: String?) {
        guard let value else { return }
        addAttribute(XMLNode.attribute(named: name, value: XMLText.attribute(value)))
    }

    fileprivate func addText(_ name: String, _ value: String?) {
        guard let value = value.map(XMLText.text), !value.isEmpty else { return }
        addChild(XMLElement(name: name, stringValue: value))
    }

    fileprivate func addExternalRefs(_ refs: [ExternalRef]) {
        for ref in refs {
            let element = XMLElement(name: "externalRef")
            element.set("provider", ref.provider.rawValue)
            element.set("value", ref.value)
            addChild(element)
        }
    }

    /// A `<cast>` or a `<crew>`, holding its participants, when there are any.
    fileprivate func addParticipants(_ name: String, _ participants: [Participant]) {
        guard !participants.isEmpty else { return }
        let element = XMLElement(name: name)
        for participant in participants { element.addChild(ContainerFile.participantElement(participant)) }
        addChild(element)
    }

    fileprivate func participants() throws -> [Participant] {
        try elements(forName: "participant").map {
            Participant(name: try $0.required("name"), roles: $0.roles(), externalRefs: try $0.externalRefs())
        }
    }

    /// A participant's `<role>` children, in order, each trimmed, an empty one skipped. A `role`
    /// attribute is not read: the roles are the children, and nothing reads both shapes.
    fileprivate func roles() -> [String] {
        elements(forName: "role").compactMap { element in
            let role = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return role.isEmpty ? nil : role
        }
    }

    fileprivate func attribute(_ name: String) -> String? {
        attribute(forName: name)?.stringValue
    }

    fileprivate func required(_ name: String) throws -> String {
        guard let value = attribute(name) else {
            throw ContainerFileError.missingAttribute(element: self.name ?? "?", attribute: name)
        }
        return value
    }

    fileprivate func integer(_ name: String) throws -> Int {
        let value = try required(name)
        guard let integer = Int(value) else {
            throw ContainerFileError.invalidValue(element: self.name ?? "?", attribute: name, value: value)
        }
        return integer
    }

    fileprivate func bool(_ name: String) throws -> Bool? {
        guard let value = attribute(name) else { return nil }
        switch value {
        case "true": return true
        case "false": return false
        default: throw ContainerFileError.invalidValue(element: self.name ?? "?", attribute: name, value: value)
        }
    }

    fileprivate func child(_ name: String) -> XMLElement? {
        elements(forName: name).first
    }

    fileprivate func text(_ name: String) -> String? {
        child(name)?.stringValue.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    fileprivate func requiredText(_ name: String) throws -> String {
        guard let value = text(name) else {
            throw ContainerFileError.missingElement(element: self.name ?? "?", child: name)
        }
        return value
    }

    fileprivate func externalRefs() throws -> [ExternalRef] {
        try elements(forName: "externalRef").map {
            ExternalRef(provider: Provider(rawValue: try $0.required("provider")), value: try $0.required("value"))
        }
    }
}
