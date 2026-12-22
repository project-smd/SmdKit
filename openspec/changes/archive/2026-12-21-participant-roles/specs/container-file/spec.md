<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright (c) 2026 the smddb project authors -->

## MODIFIED Requirements

### Requirement: The container's fields are written in a fixed order, and empty ones are omitted
Under the root the writer SHALL emit, in this order: `<title>`; `<year>` when the year is set,
with `inTitle="true"` when `yearInTitle` is true; `<premiered>` when the container has a first date,
as `yyyy-mm-dd`; `<typeLabel>`; `<outline>`; one `<externalRef provider="…" value="…"/>` per external
reference; `<cast>` and then `<crew>`, each holding one `<participant name>` per participant in
the order credited; `<alternatives>` with a `default`
attribute when one is set, holding one `<alternative id sequence>` per alternative with its
`<title>` and `<outline>`; `<features>` holding one `<feature id type>` per feature with its
`<title>` and one `<participant name>` per participant; one `<sequence>` per sequence, with
`id` when set and `exploded` only when it is not `never`; and `<extras>`, with `anchor` when set,
when there are extras or an anchor. Every `<participant>`, in the cast, the crew or a feature, SHALL
hold one `<role>` per role of the participant's, in the order credited, and then one
`<externalRef provider="…" value="…"/>` per external reference of the participant's; it SHALL carry
no `role` attribute, and the reader SHALL NOT read one. A text element whose value is nil or empty, an attribute whose value is nil, and
an `<alternatives>`, `<features>`, `<cast>` or `<crew>` with nothing in it SHALL be omitted, so a
role that is empty is not written.

#### Scenario: a year that is part of the name
- **WHEN** a series with `year` 1963 and `yearInTitle` true is written
- **THEN** the document has `<year inTitle="true">1963</year>`

#### Scenario: a year kept apart
- **WHEN** a season with `year` 1976 and `yearInTitle` false is written
- **THEN** the document has `<year>1976</year>` with no `inTitle` attribute

#### Scenario: an exploded sequence
- **WHEN** a sequence with id `dvd-order` and `exploded` `allowed` is written
- **THEN** its element is `<sequence id="dvd-order" exploded="allowed">`

#### Scenario: an episode with its credits
- **WHEN** an episode container that premiered on 2022-09-21, with two of its cast, one with a character
  and a provider's reference and one with neither, and a director, is written and read
- **THEN** the document has `<premiered>2022-09-21</premiered>` after its title, a `<cast>` holding the
  two participants in order and then a `<crew>` holding the director, the first participant holds a
  `<role>` with the character and then an `<externalRef>`, the second is one compact element, and the
  container reads back equal

#### Scenario: a participant with two roles
- **WHEN** an episode whose crew is one participant with the roles `Director` and `Writer` and a
  `wikidata` reference is written and read
- **THEN** the `<participant>` holds `<role>Director</role>`, then `<role>Writer</role>`, then the
  `<externalRef>`, and the participant reads back with both roles in that order

#### Scenario: a role attribute left in a file
- **WHEN** an episode whose crew holds `<participant name="Toby Haynes" role="Director"/>` is read
- **THEN** the crew is one participant named `Toby Haynes` with no roles

#### Scenario: a participant on a feature known to a provider
- **WHEN** a commentary feature whose participant carries a `tmdb` reference is written and read
- **THEN** the `<participant>` holds an `<externalRef>` with that provider and value, and the
  participant reads back with it

Pinned by: `Tests/SmdKitTests/SmdKitTests.swift` (`theFieldsAreWrittenInTheirOrder`, `aContainersCreditsAreWrittenInTheirOrder`,
`aParticipantCarriesItsReferences`, `aParticipantsRolesAreWrittenInOrder`, `containerSurvivesTheFile`, `childrenAreNamedByIdentity`).

### Requirement: A written container reads back equal
`ContainerFile.container(from: ContainerFile.data(for: c))` SHALL equal `c` when every string in
`c` other than a `ContainerID` or an `ItemID` holds only characters XML 1.0 can carry and no
carriage return; when every such string written as an attribute holds no tab or line feed either;
when every optional text field and every role is either nil or non-empty with no leading or trailing
whitespace; when `yearInTitle` is true only with a year; and when a default alternative is set only
with alternatives. Outside those conditions the value SHALL still be read back, per "Every written
container can be read back", but it comes back different: an empty optional text as nil, an empty
role left out of its participant's roles, text with surrounding whitespace trimmed, a carriage return
(alone or before a line feed) as a line feed, a tab or line break in an attribute as a space, with a
carriage return and line feed as one space, a character XML 1.0 cannot carry removed, `yearInTitle`
without a year as false, and a default without alternatives as nil. The writer SHALL fold the
carriage returns, and the tabs and line breaks in attributes, before it writes, so the file holds
each value as it reads back and a value reads back the same whichever platform wrote it.

#### Scenario: the worked example
- **WHEN** a serial with three alternatives, two features, three sequences including one of refs, an extras anchor and a cross-container ref is written and read back with its own id expected
- **THEN** the value read equals the value written

#### Scenario: line ends in text
- **WHEN** a container whose outline is `one`, a carriage return and line feed, `two`, a carriage return and `three` is written and read back
- **THEN** the outline read is `one`, a line feed, `two`, a line feed and `three`

#### Scenario: whitespace in an attribute
- **WHEN** a sequence whose id is `a`, a tab, `b`, a carriage return and line feed, and `c` is written and read back
- **THEN** the sequence id read is `a b c`

#### Scenario: an empty role
- **WHEN** a participant whose roles are `Director`, an empty string and `Writer` is written and read back
- **THEN** the roles read are `Director` and `Writer`

Pinned by: `Tests/SmdKitTests/SmdKitTests.swift` (`containerSurvivesTheFile`, `childrenAreNamedByIdentity`, `everyWrittenContainerReadsBack`, `aRoundTripDriftsOnlyAsStated`).
