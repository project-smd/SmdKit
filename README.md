<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright (c) 2026 the smddb project authors -->

<p align="center">
  <a href="https://github.com/project-smd/SmdKit/actions/workflows/smdkit.yml">
    <img src="https://github.com/project-smd/SmdKit/actions/workflows/smdkit.yml/badge.svg" alt="Build">
  </a>
  <a href="https://swiftpackageindex.com/project-smd/SmdKit">
    <img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fproject-smd%2FSmdKit%2Fbadge%3Ftype%3Dswift-versions" alt="Swift versions">
  </a>
  <a href="https://codecov.io/gh/project-smd/SmdKit">
    <img src="https://codecov.io/gh/project-smd/SmdKit/graph/badge.svg" alt="Code coverage">
  </a>
  <a href="https://swiftpackageindex.com/project-smd/SmdKit">
    <img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fproject-smd%2FSmdKit%2Fbadge%3Ftype%3Dplatforms" alt="Platforms">
  </a>
  <a href="https://www.apache.org/licenses/LICENSE-2.0">
    <img src="https://img.shields.io/badge/License-Apache_2.0-blue.svg" alt="License: Apache 2.0">
  </a>
</p>

# SmdKit

The parts of [smddb](https://github.com/project-smd/smd-tools) that are not an app: the
container model from its `Proposals/ContainerDatabase.md`, the file each container is kept as in
the data repository, and the interface a tool asks the database through. The macOS ingestion tool
in smd-tools depends on it; so will a validator for CI and the
[silo](https://github.com/media-silo/silo-server), a server serving a library of the same
containers, which is why it is a package of its own, in a repository of its own, with no
Apple-only dependency in it.

Tracked by its `main` branch until it has a release to pin to, as MakeMKVKit is.

```sh
swift test
```

## What is here

- `Container` and the types under it — `Sequence`, `Entry`, `Alternative`, `Feature`,
  `ExternalRef` — are the sidecar proposal's elements as values, named as it names them. What
  the file's reader would refuse cannot be built: `ContainerID`, `ItemID` and `Title` check
  their text where they are made, and `Entry` has one case per kind (`leaf`, `child`, `ref`),
  each with only its own fields.
- `ContainerFile` reads and writes one container as XML. Every container it writes reads back.
- `ContainerDatabase` is what a client asks: every container, one by id, the ones a provider's
  id names, and save; and the two calls a service would answer, a provisional id for a new
  container and a contribution of containers offered to smddb, refused whole when a container
  names one neither the database nor the contribution holds. `roots()` — what nothing holds — is
  derived from those.
- `LocalRepository` is the phase 1 implementation: a folder that is a clone of the data
  repository. It mints a provisional id itself, and contributes by writing files the user commits.

- `SmdSidecar`, a target of its own, is the `.smd` as a library keeps it: `Sidecar` is a
  `Container` plus which file holds each presentation of each item — with the binding it was made
  from and the rule layers that made it — where each child's sidecar is, and the `<rules>` of the
  container and of each binding that has its own — which version of the rules, kept as files in a
  folder beside the sidecar, the server that encodes the library applies; the rules themselves are
  never read here — whose each attributed outline or artwork kind is, and which of a provider's
  references the library declined; and `SidecarFile` reads and writes it as the repository file
  with those facts in.
  Writing has an update mode that changes only the library's facts in a document that is
  already on disk, leaving comments and hand-written fields alone.

Discs, releases and bindings are not here yet. They arrive with the identify and bind steps of
the ingestion flow, when their shape is known from use rather than from the proposal.

## The repository layout

`Hosting.md` says the one thing that is expensive to change is the repository layout, so it is
stated here rather than left implicit in the code.

**One folder per container, laid out as the tree of homes.** `containers/` holds a folder for each
container nothing holds, and each container's folder holds its document as `container.xml` and the
folders of the containers it holds as children:

```
containers/
  Doctor Who (1963) [6a1f0c2e9b7d4e3a]/
    container.xml
    13 - Season 13 [00000000000000a3]/
      container.xml
      03 - Pyramids of Mars [3b9e01d4c7a25f60]/
        container.xml
```

A folder is named for the container's title, written as a library writes a folder name, and its id
in square brackets. A child's name begins with its position among its home's children, padded to two
digits or as many as the count needs, so that a listing shows a season's serials in their order
rather than their titles'. The layout is `Hosting.md`'s, which argues it: the repository is edited by
hand in phase 1, and a flat folder of ids cannot be navigated. Its cost is the one the flat layout
was chosen to avoid. A path that encodes the parent changes when the parent does, so a retitle
renames a folder, a new home moves a subtree, and an insertion renumbers the siblings after it.
`LocalRepository` makes every one of those moves itself, on every save, so the tree always follows
the data. A clone in the flat layout is converted by its first save, or by `settle()`.

**The id is the identity, and the name is for people.** The id is sixteen lowercase hex
characters — 64 random bits — minted when the container is created and never reissued, as the
database proposal specifies. Random rather than a slug because a slug has to be unique across
the whole database, which makes every "season-14" a negotiation. Random rather than sequential because
a clone of the repository mints ids without asking anyone. Sixteen characters rather than a
UUID because the corpus is thousands of files, not billions, and an id is read in refs and
folder names: at ten million containers the chance of any two colliding is about one in four
hundred thousand, and a collision is two folders for one id, which the listing refuses.
The reader checks the shape and not the provenance, so any tool that draws sixteen hex
characters mints a valid id. A container is found by the id at the end of its folder's name, never by
its path, and the id is also the root element's `id` attribute: a document whose id disagrees with
its folder's is refused, the format's usual trade, duplicate for legibility and verify mechanically.
The reader does not check a folder's position or title; the validator reports a stale one, and the
next save fixes it.

**The file is the sidecar's `<container>` element with a library's facts taken out and the
database's put in.** Read against an `.smd`, the differences are exactly the ones the database
proposal lists:

| `.smd` | Repository file | Why |
| --- | --- | --- |
| `id="talons-of-weng-chiang"`, relative to the tree | `id="<16 hex>"`, global | Identity is minted here |
| `<item type="container" smd="Season 14/season.smd"/>` | `<item type="container" container="<16 hex>"/>` | A child is named by identity, not by where a library put it |
| `nfo="tvshow.nfo"` | `<externalRef provider="tvdb" value="76107"/>` | The NFO is where a library keeps the provider's id; here the id is the fact |
| `<presentation file="…">`, with its `<source binding>` and `<transform>` | absent | Which file holds a thing, and how this library made it, are a library's facts |
| `<rules path="rules" activeVersion="4"/>`, on a container or, naming a binding, on an item | absent | How a library encodes a container's files is its own policy |
| `<attribution subject="outline" provider="tmdb" value="…" read="2026-11-05"/>` | absent | A provider's contributors' writing or image is credited where it is kept, with the day it was read so that a provider's terms on keeping it can be honoured, and is not the database's to hold |
| `<declined provider="tmdb" value="…"/>` | absent | What a library chose not to hold is its own choice |
| `<item ref="behind-the-sofa#s13-pyramids"/>` | `<item ref="<16 hex>#s13-pyramids"/>` | Same form, global id |

Everything else — titles, `year` (with `inTitle="true"` when the year is part of the name),
`premiered` (the day it was first broadcast or released, `yyyy-mm-dd`), `typeLabel`, `outline`,
`listed`, `<cast>` and `<crew>`, `<alternatives default="…">`, `<features>`, `<participant>` with
its `<role>`s, in the order credited, and its own `<externalRef>`s, `<sequence>`, `<item>`,
`optional`, `<extras anchor="…">` — is spelled as the sidecar spells it, so writing an `.smd` from
one of these is a projection and not a translation. Elements with no content are omitted; `listed`
is written only when false.

A container's parent is not recorded on the container. It is derived: a container is a root
when no other container's item names it, and its home is the one container whose item does — a
save that would give it a second refuses. The folders show the tree, but the documents are what
decide it, and reading them is one walk of the tree, which principle 1 of the database proposal keeps
small.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<container format="1" id="6a1f0c2e9b7d4e3a" type="serial">
    <title>The Talons of Weng-Chiang</title>
    <typeLabel>Story</typeLabel>
    <externalRef provider="wikidata" value="Q3475469"/>
    <alternatives default="broadcast">
        <alternative id="broadcast" sequence="parts">
            <title>Broadcast version</title>
        </alternative>
    </alternatives>
    <features>
        <feature id="commentary1" type="commentary">
            <title>Commentary — Louise Jameson, John Bennett, Christopher Barry</title>
            <participant name="Louise Jameson">
                <role>Leela</role>
            </participant>
        </feature>
    </features>
    <sequence id="parts">
        <item type="episode" id="part1">
            <externalRef provider="tvdb" value="1234"/>
        </item>
    </sequence>
</container>
```

`format="1"` is the version of this shape. The reader refuses a higher number rather than
half-reading it.
