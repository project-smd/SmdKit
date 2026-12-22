// SPDX-License-Identifier: Apache-2.0
// Copyright (c) 2026 the smddb project authors

import Foundation
import Testing

@testable import SmdKit

/// An item id the test knows to be valid.
func item(_ string: String) -> ItemID { ItemID(string)! }

/// A title the test knows to be valid.
func title(_ string: String) -> Title { Title(string)! }

/// The container file and the folder behind it, checked against the worked example in the
/// proposals: Talons as a serial with three cuts, a commentary, a ref and an extra.
struct SmdKitTests {
    static let talons = Container(
        id: ContainerID("6a1f0c2e9b7d4e3a")!,
        type: .serial,
        typeLabel: "Story",
        title: title("The Talons of Weng-Chiang"),
        outline: "Fog-bound Victorian London, a stage magician, and a war criminal from the fifty-first century.",
        externalRefs: [ExternalRef(provider: .wikidata, value: "Q3475469")],
        defaultAlternative: "broadcast",
        alternatives: [
            Alternative(id: "broadcast", sequence: "parts", title: "Broadcast version"),
            Alternative(id: "se", sequence: "parts", title: "Updated special effects", outline: "2010 DVD release."),
            Alternative(id: "omnibus", sequence: "omnibus", title: "Omnibus edition"),
        ],
        features: [
            Feature(
                id: "commentary1",
                type: .commentary,
                title: "Commentary — Louise Jameson, John Bennett, Christopher Barry",
                participants: [
                    Participant(name: "Louise Jameson", roles: ["Leela"]),
                    Participant(name: "Christopher Barry", roles: ["Director"]),
                ]
            ),
            Feature(id: "music1", type: .isolatedMusic),
        ],
        sequences: [
            Sequence(
                id: "parts",
                items: [
                    .leaf(Entry.Leaf(id: item("prequel"), type: .episode, optional: true)),
                    .leaf(
                        Entry.Leaf(
                            id: item("part1"),
                            type: .episode,
                            externalRefs: [
                                ExternalRef(provider: .tvdb, value: "1234"),
                                ExternalRef(provider: .tmdb, value: "5678"),
                            ]
                        )
                    ),
                    .leaf(
                        Entry.Leaf(
                            id: item("part2"),
                            type: .episode,
                            externalRefs: [ExternalRef(provider: .tvdb, value: "1235")]
                        )
                    ),
                ]
            ),
            Sequence(
                id: "omnibus",
                items: [
                    .leaf(Entry.Leaf(id: item("omnibus-feature"), type: .episode, title: "Omnibus edition"))
                ]
            ),
            Sequence(
                id: "dvd-order",
                exploded: .allowed,
                items: [
                    .ref(EntryRef(item: item("part2"))),
                    .ref(EntryRef(item: item("part1"))),
                ]
            ),
        ],
        extrasAnchor: "part1",
        extras: [
            .leaf(Entry.Leaf(id: item("now-and-then"), type: .featurette, title: "Now and Then")),
            .ref(EntryRef(container: ContainerID("0b9e8d7c6f5a4b3c")!, item: item("s14-talons"))),
        ]
    )

    @Test func containerSurvivesTheFile() throws {
        let data = ContainerFile.data(for: Self.talons)
        let text = String(decoding: data, as: UTF8.self)
        // Spelled as the sidecar spells it, with the database's differences and nothing else.
        #expect(text.contains(#"<container format="1" id="6a1f0c2e9b7d4e3a" type="serial">"#))
        #expect(text.contains(#"<externalRef provider="wikidata" value="Q3475469"/>"#))
        #expect(text.contains(#"<alternatives default="broadcast">"#))
        #expect(text.contains(#"<item ref="0b9e8d7c6f5a4b3c#s14-talons""#))
        #expect(text.contains(#"<sequence id="dvd-order" exploded="allowed">"#))
        #expect(!text.contains("presentation"))
        #expect(!text.contains("listed"), "the default is not written")
        #expect(try ContainerFile.container(from: data, expecting: Self.talons.id) == Self.talons)
    }

    @Test func childrenAreNamedByIdentity() throws {
        let child = Container(type: .season, title: title("Season 14"), year: 1976)
        var series = Container(type: .series, title: title("Doctor Who"), year: 1963, yearInTitle: true, listed: false)
        series.sequences = [Sequence(items: [.child(Entry.Child(id: item("season-14"), container: child.id))])]
        let data = ContainerFile.data(for: series)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains(#"listed="false""#))
        #expect(text.contains(#"<year inTitle="true">1963</year>"#))
        #expect(series.displayTitle == "Doctor Who (1963)")
        #expect(child.displayTitle == "Season 14")
        #expect(String(decoding: ContainerFile.data(for: child), as: UTF8.self).contains("<year>1976</year>"))
        #expect(text.contains(#"<item type="container" id="season-14" container="\#(child.id)""#))
        let read = try ContainerFile.container(from: data)
        #expect(read == series)
        #expect(read.childContainerIDs == [child.id])
    }

    @Test func theFileIsTheSameBytesOnEveryPlatform() {
        // Foundation's serialisers write this differently on Darwin and Linux; the writer's own
        // does not, so the expectation is exact and CI, on Linux, measures it.
        var container = Container(
            id: ContainerID("fedcba9876543210")!,
            type: .serial,
            typeLabel: "Story",
            title: title("Tom & Leela <en route>")
        )
        container.externalRefs = [ExternalRef(provider: .wikidata, value: #"a"b"#)]
        container.sequences = [
            Sequence(
                id: "parts",
                items: [
                    .leaf(Entry.Leaf(id: item("part1"), type: .episode, title: "Part One")),
                    .leaf(Entry.Leaf(id: item("part2"), type: .episode)),
                ]
            )
        ]
        let expected = """
            <?xml version="1.0" encoding="UTF-8"?>
            <container format="1" id="fedcba9876543210" type="serial">
                <title>Tom &amp; Leela &lt;en route&gt;</title>
                <typeLabel>Story</typeLabel>
                <externalRef provider="wikidata" value="a&quot;b"/>
                <sequence id="parts">
                    <item type="episode" id="part1">
                        <title>Part One</title>
                    </item>
                    <item type="episode" id="part2"/>
                </sequence>
            </container>

            """
        #expect(String(decoding: ContainerFile.data(for: container), as: UTF8.self) == expected)
    }

    @Test func theFieldsAreWrittenInTheirOrder() {
        // Every field set, given to the writer in no particular order: the document puts them in
        // the spec's order, drops the nil and empty ones, and writes `exploded` only when it is not
        // `never`.
        let container = Container(
            id: ContainerID("fedcba9876543210")!,
            type: .series,
            typeLabel: "Programme",
            title: title("Doctor Who"),
            year: 1963,
            yearInTitle: true,
            outline: "Since 1963.",
            externalRefs: [ExternalRef(provider: .tvdb, value: "76107")],
            defaultAlternative: "broadcast",
            alternatives: [Alternative(id: "broadcast", sequence: "aired", title: "Broadcast", outline: "As aired.")],
            features: [
                Feature(
                    id: "c1",
                    type: .commentary,
                    title: "Commentary",
                    participants: [Participant(name: "Tom Baker")]
                )
            ],
            sequences: [
                Sequence(id: "aired", items: [.leaf(Entry.Leaf(id: item("e1"), type: .episode))]),
                Sequence(exploded: .never),
            ],
            extrasAnchor: "e1",
            extras: [.leaf(Entry.Leaf(id: item("x1"), type: .featurette))]
        )
        let expected = """
            <?xml version="1.0" encoding="UTF-8"?>
            <container format="1" id="fedcba9876543210" type="series">
                <title>Doctor Who</title>
                <year inTitle="true">1963</year>
                <typeLabel>Programme</typeLabel>
                <outline>Since 1963.</outline>
                <externalRef provider="tvdb" value="76107"/>
                <alternatives default="broadcast">
                    <alternative id="broadcast" sequence="aired">
                        <title>Broadcast</title>
                        <outline>As aired.</outline>
                    </alternative>
                </alternatives>
                <features>
                    <feature id="c1" type="commentary">
                        <title>Commentary</title>
                        <participant name="Tom Baker"/>
                    </feature>
                </features>
                <sequence id="aired">
                    <item type="episode" id="e1"/>
                </sequence>
                <sequence/>
                <extras anchor="e1">
                    <item type="featurette" id="x1"/>
                </extras>
            </container>

            """
        #expect(String(decoding: ContainerFile.data(for: container), as: UTF8.self) == expected)

        // An anchor alone still writes the extras; nothing at all writes none of the optional
        // elements.
        let anchored = Container(
            id: ContainerID("fedcba9876543210")!,
            type: .movie,
            title: title("T"),
            extrasAnchor: "e1"
        )
        #expect(String(decoding: ContainerFile.data(for: anchored), as: UTF8.self).contains(#"<extras anchor="e1"/>"#))
        let bare = String(
            decoding: ContainerFile.data(
                for: Container(
                    type: .movie,
                    typeLabel: "",
                    title: title("T"),
                    outline: "",
                    defaultAlternative: "broadcast"
                )
            ),
            as: UTF8.self
        )
        for element in [
            "<year", "<typeLabel", "<outline", "<externalRef", "<alternatives", "<features", "<sequence", "<extras",
        ] {
            #expect(!bare.contains(element), "\(element) is omitted when empty")
        }
    }

    @Test func fileRefusesWhatItCannotRead() throws {
        func read(_ xml: String, expecting: ContainerID? = nil) throws -> Container {
            try ContainerFile.container(from: Data(xml.utf8), expecting: expecting)
        }
        let id = ContainerID.mint()
        let other = ContainerID.mint()
        #expect(throws: ContainerFileError.notAContainer) {
            try read(#"<sequence id="x"/>"#)
        }
        #expect(throws: ContainerFileError.unsupportedFormat(2)) {
            try read(#"<container format="2" id="\#(id)" type="series"><title>x</title></container>"#)
        }
        #expect(throws: ContainerFileError.idMismatch(file: other, document: id)) {
            try read(#"<container format="1" id="\#(id)" type="series"><title>x</title></container>"#, expecting: other)
        }
        #expect(throws: ContainerFileError.missingElement(element: "container", child: "title")) {
            try read(#"<container format="1" id="\#(id)" type="series"/>"#)
        }
        #expect(throws: ContainerFileError.invalidValue(element: "container", attribute: "type", value: "box")) {
            try read(#"<container format="1" id="\#(id)" type="box"><title>x</title></container>"#)
        }
        #expect(throws: ContainerFileError.missingAttribute(element: "item", attribute: "container")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="container" id="s1"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.refWithIdentity("part1")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item ref="part1" id="p"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.self) {
            try read("<container format=\"1\" id=\"\(id)\" type=\"series\"><title>x</title>")
        }
        #expect(throws: ContainerFileError.invalidText(element: "title", value: "")) {
            try read(#"<container format="1" id="\#(id)" type="series"><title>   </title></container>"#)
        }
        #expect(throws: ContainerFileError.invalidText(element: "premiered", value: "2022-13-01")) {
            try read(
                #"<container format="1" id="\#(id)" type="episode"><title>x</title><premiered>2022-13-01</premiered></container>"#
            )
        }
        #expect(throws: ContainerFileError.missingAttribute(element: "participant", attribute: "name")) {
            try read(
                #"<container format="1" id="\#(id)" type="episode"><title>x</title><cast><participant><role>Leela</role></participant></cast></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "container", value: "\(other)")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="episode" id="e1" container="\#(other)"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "id", value: "")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="episode" id=""/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "id", value: "a#b")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="episode" id="a#b"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "ref", value: "\(other)#")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item ref="\#(other)#"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "ref", value: "a#b")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item ref="a#b"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "ref", value: "")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item ref=""/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "container", value: "xyz")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="container" id="s1" container="xyz"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.missingAttribute(element: "item", attribute: "type")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item id="e1"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.missingAttribute(element: "item", attribute: "id")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="episode"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "sequence", attribute: "exploded", value: "sometimes"))
        {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence exploded="sometimes"/></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "container", attribute: "listed", value: "yes")) {
            try read(#"<container format="1" id="\#(id)" type="series" listed="yes"><title>x</title></container>"#)
        }
        #expect(throws: ContainerFileError.invalidValue(element: "item", attribute: "optional", value: "1")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><sequence><item type="episode" id="e1" optional="1"/></sequence></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidValue(element: "year", attribute: "inTitle", value: "TRUE")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><year inTitle="TRUE">1963</year></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidText(element: "year", value: "MCMLXIII")) {
            try read(
                #"<container format="1" id="\#(id)" type="series"><title>x</title><year>MCMLXIII</year></container>"#
            )
        }
        #expect(throws: ContainerFileError.invalidText(element: "year", value: " 1963")) {
            try read(#"<container format="1" id="\#(id)" type="series"><title>x</title><year> 1963</year></container>"#)
        }
        // The open vocabularies are read as given.
        let open = try read(
            #"<container format="1" id="\#(id)" type="series"><title>x</title><externalRef provider="anidb" value="1"/><features><feature id="f" type="trivia"/></features><sequence><item type="special" id="e1"/></sequence></container>"#
        )
        #expect(open.externalRefs == [ExternalRef(provider: Provider(rawValue: "anidb"), value: "1")])
        #expect(open.features.first?.type == FeatureType(rawValue: "trivia"))
        #expect(
            open.sequences.first?.items == [.leaf(Entry.Leaf(id: item("e1"), type: EntryType(rawValue: "special")!))]
        )
    }

    @Test func aContainersCreditsAreWrittenInTheirOrder() throws {
        // The first date after the year, and the cast and then the crew after the references, each
        // participant holding its own references; then everything read back as it was written.
        let episode = Container(
            id: ContainerID("0123456789abcdef")!,
            type: .episode,
            title: title("Kassa"),
            outline: "A man looks for his sister.",
            premiered: CalendarDate("2022-09-21"),
            cast: [
                Participant(
                    name: "Diego Luna",
                    roles: ["Cassian Andor"],
                    externalRefs: [ExternalRef(provider: .wikidata, value: "Q193668")]
                ),
                Participant(name: "Kyle Soller"),
            ],
            crew: [Participant(name: "Toby Haynes", roles: ["Director"])],
            externalRefs: [ExternalRef(provider: .wikidata, value: "Q118877501")],
            sequences: [Sequence(id: "main", items: [.leaf(Entry.Leaf(id: item("feature"), type: .episode))])]
        )
        let expected = """
            <?xml version="1.0" encoding="UTF-8"?>
            <container format="1" id="0123456789abcdef" type="episode">
                <title>Kassa</title>
                <premiered>2022-09-21</premiered>
                <outline>A man looks for his sister.</outline>
                <externalRef provider="wikidata" value="Q118877501"/>
                <cast>
                    <participant name="Diego Luna">
                        <role>Cassian Andor</role>
                        <externalRef provider="wikidata" value="Q193668"/>
                    </participant>
                    <participant name="Kyle Soller"/>
                </cast>
                <crew>
                    <participant name="Toby Haynes">
                        <role>Director</role>
                    </participant>
                </crew>
                <sequence id="main">
                    <item type="episode" id="feature"/>
                </sequence>
            </container>

            """
        let data = ContainerFile.data(for: episode)
        #expect(String(decoding: data, as: UTF8.self) == expected)
        #expect(try ContainerFile.container(from: data, expecting: episode.id) == episode)

        let bare = String(
            decoding: ContainerFile.data(for: Container(type: .episode, title: title("T"))),
            as: UTF8.self
        )
        for element in ["<premiered", "<cast", "<crew"] {
            #expect(!bare.contains(element), "\(element) is omitted when empty")
        }
    }

    @Test func aParticipantCarriesItsReferences() throws {
        var serial = Container(type: .serial, title: title("Pyramids of Mars"))
        let tom = Participant(
            name: "Tom Baker",
            roles: ["The Doctor"],
            externalRefs: [
                ExternalRef(provider: .wikidata, value: "Q210061"), ExternalRef(provider: .tmdb, value: "18066"),
            ]
        )
        serial.features = [Feature(id: "c1", type: .commentary, participants: [tom])]
        let data = ContainerFile.data(for: serial)
        #expect(
            String(decoding: data, as: UTF8.self).contains(
                """
                <participant name="Tom Baker">
                                <role>The Doctor</role>
                                <externalRef provider="wikidata" value="Q210061"/>
                                <externalRef provider="tmdb" value="18066"/>
                            </participant>
                """
            )
        )
        #expect(try ContainerFile.container(from: data).features.first?.participants == [tom])
    }

    @Test func aParticipantsRolesAreWrittenInOrder() throws {
        // Each role a <role> of its own, in the order credited, before the references; and a role
        // attribute, the shape before roles were children, is not read.
        let duffer = Participant(
            name: "Matt Duffer",
            roles: ["Director", "Writer"],
            externalRefs: [ExternalRef(provider: .wikidata, value: "Q28830394")]
        )
        let episode = Container(type: .episode, title: title("The Bite"), crew: [duffer])
        let data = ContainerFile.data(for: episode)
        #expect(
            String(decoding: data, as: UTF8.self).contains(
                """
                    <crew>
                        <participant name="Matt Duffer">
                            <role>Director</role>
                            <role>Writer</role>
                            <externalRef provider="wikidata" value="Q28830394"/>
                        </participant>
                    </crew>
                """
            )
        )
        #expect(try ContainerFile.container(from: data).crew == [duffer])

        let id = ContainerID("0123456789abcdef")!
        let leftover = Data(
            #"<container format="1" id="\#(id)" type="episode"><title>x</title><crew><participant name="Toby Haynes" role="Director"/></crew></container>"#
                .utf8
        )
        #expect(try ContainerFile.container(from: leftover).crew == [Participant(name: "Toby Haynes")])
    }

    @Test func calendarDatesAreCheckedEverywhere() throws {
        #expect(CalendarDate("2022-09-21")?.description == "2022-09-21")
        #expect(CalendarDate("2022-09-21") == CalendarDate(year: 2022, month: 9, day: 21))
        #expect(CalendarDate("2022-02-30") == nil)
        #expect(CalendarDate("2022-13-01") == nil)
        #expect(CalendarDate("2022-00-10") == nil)
        #expect(CalendarDate("2024-02-29") != nil, "a leap year")
        #expect(CalendarDate("1900-02-29") == nil, "a century that is not a leap year")
        #expect(CalendarDate("2000-02-29") != nil, "a century that is")
        #expect(CalendarDate("2022-9-21") == nil, "unpadded")
        #expect(CalendarDate("22-09-21") == nil)
        #expect(CalendarDate("2022-09-21T00:00:00Z") == nil)
        #expect(CalendarDate("+022-09-21") == nil)
        #expect(CalendarDate(year: 5, month: 1, day: 2)?.description == "0005-01-02")
        #expect(CalendarDate("1963-11-23")! < CalendarDate("1975-10-25")!)
        #expect(
            try JSONDecoder().decode(CalendarDate.self, from: Data(#""2022-09-21""#.utf8)) == CalendarDate("2022-09-21")
        )
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(CalendarDate.self, from: Data(#""2022-02-30""#.utf8))
        }
        #expect(
            String(decoding: try JSONEncoder().encode(CalendarDate("2022-09-21")!), as: UTF8.self) == #""2022-09-21""#
        )
    }

    @Test func aContainerCarriesItsCredits() {
        let luna = Participant(
            name: "Diego Luna",
            roles: ["Cassian Andor"],
            externalRefs: [ExternalRef(provider: .wikidata, value: "Q193668")]
        )
        let haynes = Participant(
            name: "Toby Haynes",
            roles: ["Director"],
            externalRefs: [ExternalRef(provider: .wikidata, value: "Q7811842")]
        )
        let episode = Container(
            type: .episode,
            title: title("Kassa"),
            premiered: CalendarDate("2022-09-21"),
            cast: [luna],
            crew: [haynes]
        )
        #expect(episode.premiered?.description == "2022-09-21")
        #expect(episode.cast == [luna])
        #expect(episode.crew == [haynes])
        #expect(Container(type: .movie, title: title("T")).premiered == nil)
    }

    @Test func aParticipantMayHaveSeveralRoles() {
        // One person who directed and wrote is one participant holding both jobs, in the order
        // credited; a participant with no role holds none.
        let duffer = Participant(
            name: "Matt Duffer",
            roles: ["Director", "Writer"],
            externalRefs: [ExternalRef(provider: .wikidata, value: "Q28830394")]
        )
        let episode = Container(type: .episode, title: title("The Bite"), crew: [duffer])
        #expect(episode.crew.count == 1)
        #expect(episode.crew.first?.roles == ["Director", "Writer"])
        #expect(Participant(name: "Kyle Soller").roles.isEmpty)
    }

    @Test func containerIDsAreCheckedEverywhere() throws {
        #expect(ContainerID("0123456789abcdef")?.value == "0123456789abcdef")
        #expect(ContainerID("0123456789abcdef")?.description == "0123456789abcdef")
        #expect(ContainerID("0123456789ABCDEF") == nil)
        #expect(ContainerID(UUID().uuidString.lowercased()) == nil)
        #expect(ContainerID("0123456789abcde") == nil, "fifteen characters")
        let minted = ContainerID.mint()
        #expect(ContainerID(minted.value) == minted)
        #expect(Container(type: .movie, title: title("A")).id != Container(type: .movie, title: title("B")).id)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ContainerID.self, from: Data(#""not-an-id""#.utf8))
        }
        do {
            _ = try JSONDecoder().decode(ContainerID.self, from: Data(#""not-an-id""#.utf8))
        } catch DecodingError.dataCorrupted {
        } catch {
            Issue.record("decoding a malformed id threw \(error), not dataCorrupted")
        }
    }

    @Test func itemIDsNameOneItem() throws {
        #expect(ItemID("part1")?.value == "part1")
        #expect(ItemID("") == nil)
        #expect(ItemID("a#b") == nil)
        #expect(ItemID("a\nb") == nil)
        #expect(ItemID("a\tb") == nil)
        #expect(ItemID("a\rb") == nil)
        #expect(ItemID("a\u{1}b") == nil)
        #expect(try JSONDecoder().decode(ItemID.self, from: Data(#""part1""#.utf8)) == item("part1"))
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ItemID.self, from: Data(#""""#.utf8))
        }
        #expect(String(decoding: try JSONEncoder().encode(item("part1")), as: UTF8.self) == #""part1""#)
    }

    @Test func titlesAreTrimmedAndNonEmpty() throws {
        #expect(Title(" Doctor Who ")?.rawValue == "Doctor Who")
        #expect(Title("   ") == nil)
        #expect(Title("") == nil)
        #expect(Title("a\u{1}b") == nil)
        #expect(
            Title(rawValue: " Doctor Who") == nil,
            "the raw value is the trimmed title, so untrimmed text is not one"
        )
        #expect(try JSONDecoder().decode(Title.self, from: Data(#""Doctor Who""#.utf8)) == title("Doctor Who"))
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Title.self, from: Data(#""  ""#.utf8))
        }
        #expect(String(decoding: try JSONEncoder().encode(title("Doctor Who")), as: UTF8.self) == #""Doctor Who""#)
    }

    @Test func entryTypesAreOpenExceptForContainer() throws {
        #expect(EntryType(rawValue: "special")?.rawValue == "special")
        #expect(EntryType(rawValue: "container") == nil)
        #expect(Provider(rawValue: "anidb").title == "anidb")
        #expect(Provider.tmdb.title == "TMDb")
        #expect(Provider.known == [.tvdb, .tmdb, .imdb, .wikidata])
        #expect(
            [Provider.tvdb, .tmdb, .imdb, .wikidata, .thediscdb, .upc, .asin].map(\.rawValue) == [
                "tvdb", "tmdb", "imdb", "wikidata", "thediscdb", "upc", "asin",
            ]
        )
        #expect(
            [Provider.tvdb, .tmdb, .imdb, .wikidata, .thediscdb, .upc, .asin].map(\.title) == [
                "TVDB", "TMDb", "IMDb", "Wikidata", "TheDiscDb", "UPC", "ASIN",
            ]
        )
        #expect([EntryType.episode, .movie, .featurette].map(\.rawValue) == ["episode", "movie", "featurette"])
        #expect(FeatureType(rawValue: "trivia").rawValue == "trivia")
        #expect([FeatureType.commentary, .isolatedMusic].map(\.rawValue) == ["commentary", "isolatedMusic"])
        #expect(String(decoding: try JSONEncoder().encode(EntryType.featurette), as: UTF8.self) == #""featurette""#)
        #expect(try JSONDecoder().decode(EntryType.self, from: Data(#""featurette""#.utf8)) == .featurette)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(EntryType.self, from: Data(#""container""#.utf8))
        }
    }

    @Test func extrasAreClassifiedByEmbysExtraTypes() {
        #expect(
            EntryType.extraTypes.map(\.rawValue) == [
                "featurette", "behindTheScenes", "deletedScene", "interview", "trailer", "scene", "short", "clip",
                "themeSong", "themeVideo",
            ]
        )
        #expect(EntryType(rawValue: "trailer") == .trailer, "a named type is the one its raw value reads as")
        #expect(
            !EntryType.extraTypes.contains(.movie),
            "a film filed among extras keeps its type, which is not an extra's"
        )
    }

    @Test func thereAreEightContainerTypes() {
        let names = ["series", "season", "serial", "arc", "volume", "collection", "episode", "movie"]
        #expect(ContainerType.allCases.map(\.rawValue) == names)
        #expect(ContainerType.allCases.map(\.title) == names.map(\.capitalized))
        #expect(ContainerType.allCases.filter(\.hasYear) == [.series, .season, .movie])
        #expect(ContainerType.season.hasYear)
        #expect(!ContainerType.serial.hasYear)
    }

    @Test func openVocabulariesEncodeAsTheirBareString() throws {
        func json<T: Encodable>(_ value: T) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let id = ContainerID("0123456789abcdef")!
        #expect(try json(id) == #""0123456789abcdef""#)
        #expect(try json(Provider.tvdb) == #""tvdb""#)
        #expect(try json(FeatureType.commentary) == #""commentary""#)
        #expect(try json(ContainerType.serial) == #""serial""#)
        #expect(try json(Exploded.allowed) == #""allowed""#)
        let ref = ExternalRef(provider: .tvdb, value: "76107")
        #expect(try JSONDecoder().decode(ExternalRef.self, from: JSONEncoder().encode(ref)) == ref)
        #expect(try JSONDecoder().decode(ContainerID.self, from: Data(json(id).utf8)) == id)
    }

    @Test func anEntrysKindDeterminesItsFields() {
        let ref = Entry.ref(EntryRef(item: item("part2")))
        #expect(ref.id == nil)
        let other = ContainerID("0123456789abcdef")!
        let child = Entry.child(Entry.Child(id: item("s1"), container: other))
        #expect(child.id == item("s1"))
        var container = Container(type: .series, title: title("Doctor Who"))
        container.sequences = [Sequence(items: [child])]
        container.extras = [.ref(EntryRef(container: other, item: item("s14-talons")))]
        #expect(container.childContainerIDs == [other], "a ref into another container is not a child")
        #expect(container.itemIDs == [item("s1")], "and declares no item id")

        // Children in order: every sequence in turn, then the extras.
        let (a, b, c) = (ContainerID.mint(), ContainerID.mint(), ContainerID.mint())
        container.sequences = [
            Sequence(items: [.child(Entry.Child(id: item("a"), container: a))]),
            Sequence(items: [
                .leaf(Entry.Leaf(id: item("e"), type: .episode)), .child(Entry.Child(id: item("b"), container: b)),
            ]),
        ]
        container.extras = [.child(Entry.Child(id: item("c"), container: c))]
        #expect(container.childContainerIDs == [a, b, c])
        #expect(container.itemIDs == [item("a"), item("b"), item("c"), item("e")])
    }

    @Test func itemsAreSpelledAsTheSidecarSpellsThem() {
        let child = ContainerID("0123456789abcdef")!
        var container = Container(type: .series, title: title("T"))
        container.sequences = [
            Sequence(items: [
                .leaf(Entry.Leaf(id: item("e1"), type: .episode, optional: true)),
                .child(Entry.Child(id: item("s1"), container: child, optional: true)),
                .ref(EntryRef(item: item("e1"))),
            ])
        ]
        let text = String(decoding: ContainerFile.data(for: container), as: UTF8.self)
        #expect(text.contains(#"<item type="episode" id="e1" optional="true"/>"#))
        #expect(text.contains(#"<item type="container" id="s1" optional="true" container="0123456789abcdef"/>"#))
        #expect(text.contains(#"<item ref="e1"/>"#))
    }

    @Test func everyWrittenContainerReadsBack() throws {
        // U+0001 is outside XML 1.0's Char production: no escape can write it, so the writer
        // drops it wherever it appears, and the document stays well-formed.
        let bad = "a\u{1}b"
        var container = Container(
            type: .serial,
            typeLabel: bad,
            title: title("T"),
            outline: bad,
            externalRefs: [ExternalRef(provider: .tvdb, value: bad)]
        )
        container.alternatives = [Alternative(id: bad, sequence: bad, title: bad)]
        container.features = [Feature(id: bad, type: .commentary, participants: [Participant(name: bad, roles: [bad])])]
        container.sequences = [
            Sequence(id: bad, items: [.leaf(Entry.Leaf(id: item("p1"), type: .episode, title: bad, outline: "\u{1}"))])
        ]
        container.extrasAnchor = bad
        let data = ContainerFile.data(for: container)
        let read = try ContainerFile.container(from: data, expecting: container.id)
        #expect(try ContainerFile.container(from: data) == read)
        #expect(read.outline == "ab")
        #expect(read.typeLabel == "ab")
        #expect(read.externalRefs == [ExternalRef(provider: .tvdb, value: "ab")])
        #expect(read.alternatives == [Alternative(id: "ab", sequence: "ab", title: "ab")])
        #expect(read.features.first?.participants == [Participant(name: "ab", roles: ["ab"])])
        #expect(read.sequences.first?.id == "ab")
        #expect(
            read.sequences.first?.items == [.leaf(Entry.Leaf(id: item("p1"), type: .episode, title: "ab"))],
            "an outline of nothing but U+0001 reads as none"
        )
        #expect(read.extrasAnchor == "ab")
    }

    @Test func aRoundTripDriftsOnlyAsStated() throws {
        var container = Container(type: .season, title: title("T"), outline: "one\r\ntwo\rthree")
        container.yearInTitle = true
        container.defaultAlternative = "broadcast"
        container.typeLabel = ""
        container.sequences = [
            Sequence(
                id: "a\tb\r\nc",
                items: [.leaf(Entry.Leaf(id: item("e1"), type: .episode, title: "x", outline: ""))]
            )
        ]
        container.features = [
            Feature(
                id: "a\nb",
                type: .commentary,
                participants: [Participant(name: "p", roles: ["Director", "", " ", " Writer "])]
            )
        ]
        let read = try ContainerFile.container(from: ContainerFile.data(for: container))
        #expect(
            read.outline == "one\ntwo\nthree",
            "a carriage return, alone or before a line feed, reads as a line feed"
        )
        #expect(read.yearInTitle == false, "yearInTitle without a year reads as false")
        #expect(read.defaultAlternative == nil, "a default without alternatives reads as none")
        #expect(read.typeLabel == nil, "an empty optional text reads as none")
        #expect(read.sequences.first?.items.first == .leaf(Entry.Leaf(id: item("e1"), type: .episode, title: "x")))
        #expect(
            read.sequences.first?.id == "a b c",
            "a tab in an attribute reads as a space, and a carriage return and line feed as one"
        )
        #expect(read.features.first?.id == "a b", "and so does a line feed")
        #expect(
            read.features.first?.participants.first?.roles == ["Director", "Writer"],
            "an empty role is left out, and a role is trimmed"
        )
    }

    @Test func textIsTrimmedOnRead() throws {
        let container = Container(type: .movie, title: title("T"), outline: " Fog-bound London ")
        let read = try ContainerFile.container(from: ContainerFile.data(for: container))
        #expect(read.outline == "Fog-bound London")
    }

    @Test func repositoryKeepsOneFilePerContainer() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        // An empty folder, or none, is an empty database and not an error.
        #expect(try await repository.containers().isEmpty)
        #expect(try await repository.container(Self.talons.id) == nil)

        let season = Container(
            type: .season,
            title: title("Season 14"),
            externalRefs: [ExternalRef(provider: .tvdb, value: "76107/14")]
        )
        var series = Container(
            type: .series,
            title: title("Doctor Who (1963)"),
            externalRefs: [ExternalRef(provider: .tvdb, value: "76107")]
        )
        series.sequences = [Sequence(items: [.child(Entry.Child(id: item("season-14"), container: season.id))])]
        try await repository.save(series)
        try await repository.save(season)
        try await repository.save(Self.talons)

        #expect(
            FileManager.default.fileExists(
                atPath: folder.appendingPathComponent(
                    "containers/Doctor Who (1963) [\(series.id)]/01 - Season 14 [\(season.id)]/container.xml"
                ).path
            ),
            "the season in its home's folder, numbered"
        )
        #expect(try await repository.containers().count == 3)
        #expect(try await repository.container(Self.talons.id) == Self.talons)
        #expect(try await repository.containers(matching: ExternalRef(provider: .tvdb, value: "76107")) == [series])
        #expect(try await repository.containers(matching: ExternalRef(provider: .tvdb, value: "1")).isEmpty)
        // Roots are what nothing holds: the season is inside the series, Talons is loose.
        #expect(Set(try await repository.roots().map(\.id)) == [series.id, Self.talons.id])

        // Saving again replaces, and a stray file or folder is refused with its name rather than skipped.
        series.title = title("Doctor Who")
        try await repository.save(series)
        #expect(try await repository.container(series.id)?.title == title("Doctor Who"))
        let notes = folder.appendingPathComponent("containers/notes.xml")
        try Data("<container/>".utf8).write(to: notes)
        await #expect(throws: LocalRepositoryError.self) {
            try await repository.containers()
        }
        try FileManager.default.removeItem(at: notes)
        let stray = folder.appendingPathComponent("containers/notes", isDirectory: true)
        try FileManager.default.createDirectory(at: stray, withIntermediateDirectories: true)
        do {
            _ = try await repository.containers()
            Issue.record("a folder named for no id was skipped")
        } catch LocalRepositoryError.unexpectedFile(let url) {
            #expect(url.lastPathComponent == "notes")
        }
    }

    @Test func anEmptyFileIsMalformed() async throws {
        // Zero bytes are a write cut short, not a document. On Linux the event parser calls them
        // well-formed and the document parser crashes on them, so this is a crash there unless
        // the reader refuses them first.
        #expect(throws: ContainerFileError.malformed("the document is empty")) {
            try ContainerFile.container(from: Data())
        }

        // And one such file in a repository is an unreadable file, not a crashed listing.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        let kept = Container(type: .movie, title: title("Kept"))
        try await repository.save(kept)
        let empty = ContainerID("0123456789abcdef")!
        let emptyFolder = repository.containersURL.appendingPathComponent("Cut Short [\(empty)]", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyFolder, withIntermediateDirectories: true)
        try Data().write(to: emptyFolder.appendingPathComponent(LocalRepository.containerFileName))
        do {
            _ = try await repository.containers()
            Issue.record("a zero-byte file was read")
        } catch LocalRepositoryError.unreadable(let url, .malformed) {
            #expect(url.deletingLastPathComponent().lastPathComponent == "Cut Short [\(empty)]")
        }
        await #expect(throws: LocalRepositoryError.self) { try await repository.container(empty) }
    }

    @Test func aFileNamedForOneIdHoldingAnotherIsUnreadable() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        let a = ContainerID("0123456789abcdef")!
        let document = Container(id: ContainerID("fedcba9876543210")!, type: .movie, title: title("T"))
        try await repository.save(document)
        let saved = try #require(try repository.url(of: document.id)).deletingLastPathComponent()
        let renamed = repository.containersURL.appendingPathComponent("T [\(a)]", isDirectory: true)
        try FileManager.default.moveItem(at: saved, to: renamed)
        do {
            _ = try await repository.containers()
            Issue.record("a folder named for one id holding another was read")
        } catch LocalRepositoryError.unreadable(let url, .idMismatch(file: a, document: document.id)) {
            #expect(url.deletingLastPathComponent().lastPathComponent == "T [\(a)]")
        }
    }

    @Test func everyReadGoesToDisk() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        var container = Container(
            type: .movie,
            title: title("Before"),
            externalRefs: [ExternalRef(provider: .tmdb, value: "1")]
        )
        try await repository.save(container)
        #expect(try await repository.container(container.id)?.title == title("Before"))
        #expect(try await repository.containers().map(\.title) == [title("Before")])
        #expect(try await repository.containers(matching: ExternalRef(provider: .tmdb, value: "1")).count == 1)

        // Replaced on disk as an editor or a git pull would, not through the repository.
        container.title = title("After")
        container.externalRefs = [ExternalRef(provider: .tmdb, value: "2")]
        try ContainerFile.data(for: container).write(to: try #require(try repository.url(of: container.id)))
        #expect(try await repository.container(container.id)?.title == title("After"))
        #expect(try await repository.containers().map(\.title) == [title("After")])
        #expect(try await repository.containers(matching: ExternalRef(provider: .tmdb, value: "1")).isEmpty)
        #expect(try await repository.containers(matching: ExternalRef(provider: .tmdb, value: "2")).count == 1)
    }

    @Test func matchingSearchesOnlyTheContainersOwnReferences() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        try await repository.save(Self.talons)
        // Talons' first part carries TVDB 1234 on its item, not on the container.
        #expect(try await repository.containers(matching: ExternalRef(provider: .tvdb, value: "1234")).isEmpty)
        // Provider and value both have to match.
        #expect(try await repository.containers(matching: ExternalRef(provider: .tvdb, value: "Q3475469")).isEmpty)
        #expect(
            try await repository.containers(matching: ExternalRef(provider: .wikidata, value: "Q3475469")) == [
                Self.talons
            ]
        )
    }

    @Test func aSaveNeverBreaksTheListing() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        let container = Container(type: .movie, title: title("T"), outline: "a\u{1}b")
        try await repository.save(container)
        #expect(try await repository.containers().map(\.id) == [container.id])
    }

    @Test func aProvisionalIDIsOneTheRepositoryHasNoFileFor() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        try await repository.save(Self.talons)
        let before = try FileManager.default.contentsOfDirectory(atPath: repository.containersURL.path)

        let id = try await repository.provisionalID()
        #expect(id != Self.talons.id)
        #expect(try repository.url(of: id) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: repository.containersURL.path) == before)
    }

    @Test func aContributionNamesOnlyContainersSomeoneHolds() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        let season = Container(type: .season, title: title("Season 14"))
        var series = Container(type: .series, title: title("Doctor Who (1963)"))
        series.sequences = [Sequence(items: [.child(Entry.Child(id: item("season-14"), container: season.id))])]

        // The season is in neither the repository nor the contribution.
        await #expect(
            throws: ContributionError.missing([ContributionError.Missing(container: series.id, names: season.id)])
        ) {
            try await repository.contribute([series])
        }
        #expect(try await repository.containers().isEmpty)

        // Carried with it, it is accepted.
        #expect(
            try await repository.contribute([series, season])
                == .written([
                    try #require(try repository.url(of: series.id)), try #require(try repository.url(of: season.id)),
                ])
        )

        // A ref into a container nobody holds is refused as a child is, and every failure is named.
        // A ref with no container points within its own, and is not checked.
        let elsewhere = ContainerID("00000000000000a3")!
        var tales = Container(type: .series, title: title("Tales of the TARDIS"))
        tales.extras = [
            .ref(EntryRef(container: elsewhere, item: item("pyramids"))),
            .ref(EntryRef(item: item("own"))),
            .child(Entry.Child(id: item("next"), container: ContainerID("00000000000000a4")!)),
        ]
        await #expect(
            throws: ContributionError.missing([
                ContributionError.Missing(container: tales.id, names: elsewhere),
                ContributionError.Missing(container: tales.id, names: ContainerID("00000000000000a4")!),
            ])
        ) {
            try await repository.contribute([tales])
        }

        // Each refusal says what it names, in words.
        #expect(
            ContributionError.missing([ContributionError.Missing(container: tales.id, names: elsewhere)])
                .localizedDescription
                == "\(tales.id) names \(elsewhere), which neither the database nor the contribution holds"
        )
        #expect(
            ContributionError.duplicate([tales.id]).localizedDescription
                == "The contribution carries more than one container for \(tales.id)"
        )

        // One id twice is refused, and writes nothing.
        let film = Container(type: .movie, title: title("Alien"))
        await #expect(throws: ContributionError.duplicate([film.id])) {
            try await repository.contribute([film, film])
        }
        #expect(try await repository.container(film.id) == nil)
    }

    @Test func aContributionToTheRepositoryWritesEachFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalRepository(root: folder)
        var held = Container(type: .movie, title: title("Alien"), year: 1997)
        try await repository.save(held)
        held.year = 1979
        let new = Container(id: try await repository.provisionalID(), type: .movie, title: title("Aliens"))

        let contribution = try await repository.contribute([new, held])
        #expect(
            contribution
                == .written([
                    try #require(try repository.url(of: new.id)), try #require(try repository.url(of: held.id)),
                ])
        )
        #expect(try await repository.container(new.id) == new)
        #expect(try await repository.container(held.id)?.year == 1979)
        // Nothing but the containers' files: the folder need not be a checkout, and nothing commits.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [LocalRepository.containersFolder])
    }

    /// A repository in a fresh folder, removed by the caller.
    private static func repository() -> (LocalRepository, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SmdKitTests-\(UUID().uuidString)")
        return (LocalRepository(root: folder), folder)
    }

    /// The tree under `containers/`, as folder paths relative to it, in name order.
    private static func tree(_ repository: LocalRepository) throws -> [String] {
        let base = repository.containersURL.path
        guard let walker = FileManager.default.enumerator(atPath: base) else { return [] }
        return (walker.allObjects as? [String] ?? []).filter { path in
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: base + "/" + path, isDirectory: &isDirectory)
            return isDirectory.boolValue
        }
        .sorted()
    }

    private static func series(_ id: String, holding seasons: [Container]) -> Container {
        var series = Container(
            id: ContainerID(id)!,
            type: .series,
            title: title("Doctor Who"),
            year: 1963,
            yearInTitle: true
        )
        series.sequences = [
            Sequence(
                id: "seasons",
                items: seasons.enumerated().map {
                    .child(Entry.Child(id: item("s\($0.offset)"), container: $0.element.id))
                }
            )
        ]
        return series
    }

    @Test func theRepositoryIsLaidOutAsTheTreeOfHomes() async throws {
        let (repository, folder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: folder) }
        let season12 = Container(id: ContainerID("00000000000000a2")!, type: .season, title: title("Season 12"))
        let season13 = Container(id: ContainerID("00000000000000a3")!, type: .season, title: title("Season 13"))
        let series = Self.series("00000000000000a1", holding: [season12, season13])
        for container in [series, season12, season13] { try await repository.save(container) }
        #expect(
            try Self.tree(repository) == [
                "Doctor Who (1963) [00000000000000a1]",
                "Doctor Who (1963) [00000000000000a1]/01 - Season 12 [00000000000000a2]",
                "Doctor Who (1963) [00000000000000a1]/02 - Season 13 [00000000000000a3]",
            ]
        )

        // A title no filesystem takes is written as a library writes it, and one of which nothing
        // survives leaves the id alone.
        let covenant = Container(id: ContainerID("00000000000000b1")!, type: .movie, title: title("Alien: Covenant"))
        try await repository.save(covenant)
        #expect(try Self.tree(repository).contains("Alien- Covenant [00000000000000b1]"))
        #expect(
            LocalRepository.folderName(for: Container(id: covenant.id, type: .movie, title: title("...")))
                == "[00000000000000b1]"
        )

        // A hundred children or more widen the padding for them all.
        #expect(LocalRepository.folderName(for: season12, position: 1, of: 120) == "001 - Season 12 [00000000000000a2]")
        #expect(
            LocalRepository.folderName(for: season12, position: 120, of: 120) == "120 - Season 12 [00000000000000a2]"
        )
        #expect(LocalRepository.folderName(for: season12, position: 3, of: 9) == "03 - Season 12 [00000000000000a2]")
    }

    @Test func aSaveSettlesTheLayout() async throws {
        let (repository, folder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: folder) }
        let season12 = Container(id: ContainerID("00000000000000a2")!, type: .season, title: title("Season 12"))
        let season13 = Container(id: ContainerID("00000000000000a3")!, type: .season, title: title("Season 13"))

        // The season first, then the series that holds it: the season moves beneath.
        try await repository.save(season13)
        var series = Self.series("00000000000000a1", holding: [season13])
        try await repository.save(series)
        #expect(
            try Self.tree(repository).last == "Doctor Who (1963) [00000000000000a1]/01 - Season 13 [00000000000000a3]"
        )

        // Retitled, the series' folder is renamed with the season inside it, unchanged.
        let seasonFile = try Data(contentsOf: try #require(try repository.url(of: season13.id)))
        series.title = title("Doctor Who (Classic)")
        series.yearInTitle = false
        try await repository.save(series)
        #expect(try Self.tree(repository).first == "Doctor Who (Classic) [00000000000000a1]")
        #expect(try Data(contentsOf: try #require(try repository.url(of: season13.id))) == seasonFile)

        // Season 12 inserted before it renumbers Season 13.
        series.sequences[0].items.insert(.child(Entry.Child(id: item("s12"), container: season12.id)), at: 0)
        try await repository.save(series)
        try await repository.save(season12)
        #expect(
            try Self.tree(repository) == [
                "Doctor Who (Classic) [00000000000000a1]",
                "Doctor Who (Classic) [00000000000000a1]/01 - Season 12 [00000000000000a2]",
                "Doctor Who (Classic) [00000000000000a1]/02 - Season 13 [00000000000000a3]",
            ]
        )

        // A clone in the flat layout is converted by settle(), and one in place is left alone.
        let (flat, flatFolder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: flatFolder) }
        try FileManager.default.createDirectory(at: flat.containersURL, withIntermediateDirectories: true)
        for container in [Self.series("00000000000000c1", holding: [season13]), season13] {
            try ContainerFile.data(for: container).write(
                to: flat.containersURL.appendingPathComponent("\(container.id).xml")
            )
        }
        try await flat.settle()
        #expect(
            try Self.tree(flat) == [
                "Doctor Who (1963) [00000000000000c1]",
                "Doctor Who (1963) [00000000000000c1]/01 - Season 13 [00000000000000a3]",
            ]
        )
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: flat.containersURL.path).allSatisfy {
                !$0.hasSuffix(".xml")
            }
        )
        try await flat.settle()
        #expect(try await flat.containers().count == 2)

        // Two containers each holding the other, as only a hand edit makes them: no walk from the top
        // reaches them, so each is put at the top for the validator to find, rather than lost.
        let (ring, ringFolder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: ringFolder) }
        try FileManager.default.createDirectory(at: ring.containersURL, withIntermediateDirectories: true)
        var left = Container(id: ContainerID("00000000000000d1")!, type: .series, title: title("Left"))
        var right = Container(id: ContainerID("00000000000000d2")!, type: .series, title: title("Right"))
        left.sequences = [Sequence(items: [.child(Entry.Child(id: item("right"), container: right.id))])]
        right.sequences = [Sequence(items: [.child(Entry.Child(id: item("left"), container: left.id))])]
        for container in [left, right] {
            try ContainerFile.data(for: container).write(
                to: ring.containersURL.appendingPathComponent("\(container.id).xml")
            )
        }
        try await ring.settle()
        #expect(try Self.tree(ring) == ["Left [00000000000000d1]", "Right [00000000000000d2]"])
    }

    @Test func aContainerIsFoundByItsIdWhereverItIs() async throws {
        let (repository, folder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: folder) }
        var season = Container(id: ContainerID("00000000000000a3")!, type: .season, title: title("Season 13"))
        season.sequences = [
            Sequence(id: "stories", items: [.child(Entry.Child(id: item("talons"), container: Self.talons.id))])
        ]
        let series = Self.series("00000000000000a1", holding: [season])
        for container in [Self.talons, season, series] { try await repository.save(container) }
        #expect(try await repository.container(Self.talons.id) == Self.talons)
        let url = try #require(try repository.url(of: Self.talons.id))
        #expect(url.lastPathComponent == LocalRepository.containerFileName)
        #expect(
            url.deletingLastPathComponent().lastPathComponent == "01 - The Talons of Weng-Chiang [\(Self.talons.id)]"
        )
        #expect(
            try await repository.containers().map(\.id.value) == [
                series.id.value, season.id.value, Self.talons.id.value,
            ]
        )

        // One id in two folders fails the listing, naming the second.
        let twin = repository.containersURL.appendingPathComponent("Twin [\(season.id)]", isDirectory: true)
        try FileManager.default.createDirectory(at: twin, withIntermediateDirectories: true)
        try ContainerFile.data(for: season).write(to: twin.appendingPathComponent(LocalRepository.containerFileName))
        await #expect(throws: LocalRepositoryError.self) { try await repository.containers() }
    }

    @Test func noContainerHasTwoHomes() async throws {
        let (repository, folder) = Self.repository()
        defer { try? FileManager.default.removeItem(at: folder) }
        let season = Container(id: ContainerID("00000000000000a3")!, type: .season, title: title("Season 13"))
        let first = Self.series("00000000000000a1", holding: [season])
        let second = Self.series("00000000000000a9", holding: [season])
        try await repository.save(first)
        try await repository.save(season)
        let before = try Self.tree(repository)

        do {
            try await repository.save(second)
            Issue.record("a second home was saved")
        } catch LocalRepositoryError.twoHomes(let child, let homes) {
            #expect(child == season.id && homes == [first.id, second.id])
        }
        #expect(try Self.tree(repository) == before, "nothing written or moved")

        // A season holding its own series is a ring, refused before anything is written.
        var ring = season
        ring.sequences = [Sequence(items: [.child(Entry.Child(id: item("up"), container: first.id))])]
        await #expect(throws: LocalRepositoryError.cycle(season.id)) { try await repository.save(ring) }
        #expect(try Self.tree(repository) == before)

        // Moved in one contribution, whichever series comes first, the season moves beneath the second.
        var released = first
        released.sequences = []
        let written = try await repository.contribute([second, released])
        #expect(
            try Self.tree(repository).contains("Doctor Who (1963) [00000000000000a9]/01 - Season 13 [00000000000000a3]")
        )
        #expect(
            written
                == .written([
                    try #require(try repository.url(of: second.id)), try #require(try repository.url(of: first.id)),
                ])
        )

        // A contribution that leaves one held twice is refused whole.
        let twice = ContributionError.twoHomes([
            ContributionError.Homes(child: season.id, homes: [first.id, second.id])
        ])
        await #expect(throws: twice) { try await repository.contribute([first]) }

        // Each refusal says what it names, in words.
        let held = "\(season.id) would be held by \(first.id) and \(second.id); a container has one home"
        #expect(twice.localizedDescription == held)
        #expect(
            LocalRepositoryError.twoHomes(child: season.id, homes: [first.id, second.id]).localizedDescription == held
        )
        #expect(
            LocalRepositoryError.cycle(season.id).localizedDescription
                == "\(season.id) would hold one of its own ancestors"
        )
        let notes = repository.containersURL.appendingPathComponent("notes")
        #expect(
            LocalRepositoryError.unexpectedFile(notes).localizedDescription.hasPrefix(
                "notes is in the containers folder"
            )
        )
        #expect(
            LocalRepositoryError.unreadable(notes, .notAContainer).localizedDescription
                == "notes: \(ContainerFileError.notAContainer.localizedDescription)"
        )
    }

    @Test func slugsAreMadeFromTitles() {
        #expect(Slug.make(from: "The Talons of Weng-Chiang") == "the-talons-of-weng-chiang")
        #expect(Slug.make(from: "  Pyramids of Mars: Part 1 (1975) ") == "pyramids-of-mars-part-1-1975")
        #expect(Slug.make(from: "Café Ünïcode") == "cafe-unicode")
        #expect(Slug.make(from: "???") == "item")
        #expect(Slug.unique(from: "Part 1", avoiding: ["part-1", "part-1-2"]) == "part-1-3")
        #expect(Slug.isValid("season-14"))
        #expect(!Slug.isValid("-season"))
        #expect(!Slug.isValid("Season 14"))
    }
}
