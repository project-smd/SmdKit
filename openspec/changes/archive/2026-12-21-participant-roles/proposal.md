<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright (c) 2026 the smddb project authors -->

# A participant may have more than one role

## Why
A participant has one `role`, so a person who both directed and wrote an episode is credited twice,
once per job, each copy carrying the same name and the same references. The data repository's
Stranger Things repeats the Duffers on more than twenty episodes this way. The repetition is not
harmless. The copies can drift apart, and a reader cannot tell one person with two jobs from two
people with the same name until it compares their references.

A comma-separated role, such as `role="Director,Writer"`, was considered and rejected. It would be
a format inside an attribute that nothing specifies: whether order matters, whether a space follows
the comma, and what a role containing a comma means. A cast role is a character's name, and a
character's name can contain a comma. A list attribute separated by spaces fails the same way,
because "Cassian Andor" is one role. Child elements are the only shape that can hold free text.

The format number stays at 1. A reader that predates this change ignores `<role>` elements and
would read these participants with no roles, which would normally call for a new format number.
But the format is early in development and has three users: this package, the data repository and
silo-server. They change together, so a reading path for old files would be kept for no one. What
the number would have prevented, an old file silently read without its roles, is handled instead by
converting every file that exists when the change lands.

Tracked by <https://github.com/project-smd/SmdKit/issues/42>.

## What Changes
- `Participant.roles`, a list of strings in the order credited, replaces `Participant.role`. A cast
  member's roles are the characters they play, and a crew member's are their jobs. The initialiser
  becomes `init(name:roles:externalRefs:)`.
- Each role is written as a `<role>` child of `<participant>`, before its `<externalRef>` children,
  and the `role` attribute is neither written nor read. A role that is empty after trimming is not
  written and is skipped on reading, as every other optional text is.
- `ContainerFile.format` stays 1. A file still holding a `role` attribute reads as a participant
  with no roles, so every such file is converted when the change lands. Nothing reads both shapes.
- A sidecar matches its `<participant>` elements by name, roles and references, not by name and the
  `role` attribute, so it can still tell which participant a value changed.
- Participants are not merged. A person credited twice is still two participants, because a name is
  not an identity and only the data can say that two credits are one person.

## Landing it
The three repositories move together, in this order, with nothing released in between:

1. **SmdKit**, as specified here, with `README.md`'s example updated to the new shape.
2. **The data repository**, converted in one pull request: each `role` attribute becomes a `<role>`
   child, and the crew credits within an episode that share their references are merged into one
   participant holding both roles, in the order they were credited.
3. **silo-server**, which uses the field in more than its admin app:
   - `SiloAdminKit`: the crew drafted from Wikidata gives one participant per person, holding
     `Director` and `Writer` when that person directed and wrote. Wikidata's crew replaces only those
     two roles. A held participant keeps any other role, and is removed only when no role remains.
     `ReviewWalk.Person` carries `roles`.
   - `SiloAdmin`: the credit editor edits a list of roles, not one field.
   - `SiloAPI`, `SiloApp` and `SiloClient`: the served `Participant` carries `roles`, an array, in
     place of `role`.
   - The sidecars of any library that exists when the change lands also hold `role` attributes.
     They are rewritten, or their credits drafted again, for the same reason as the data.
