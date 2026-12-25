# Notel improvement plan

Updated: 2026-12-25

## Goal and constraints
Improve the requested editing, navigation, list, activity, timer, image, and visual details without regressing existing behavior or changing the design direction unexpectedly. Work in small, testable groups; add/adjust tests alongside behavior. Keep the final PR reviewable and report implemented/deferred items explicitly.

## Repository baseline
- Flutter/Dart app, workspace: `/home/elm/ck/notel`.
- Working tree was clean at inspection. Checked-out branch is `dev` tracking `origin/dev` (not `main` as supplied repository metadata suggested); latest commit `cc0ca1e wip`.
- No existing `plan.md` found.
- The original PR targets `dev`; the branch is `copilot/notel-improvements`.

## Work items and status

### Phase 1 — Correctness and recovery (implemented)
- [x] Fix duplicate-from-list/template to load complete source note content, not the truncated home preview; add a full-body duplicate regression test.
- [x] Refresh home image preview immediately after saving/editing a note by copying the first-image path into the provider's existing note entry.
- [x] Save background edits as a separate recovery draft; offer restore or discard on launch without changing the saved note. Explicit Save/back confirmation remain.
- [x] Track the active note for reopening after a crash and the last accessed note for navigation.
- [x] Fix embedded-image backup collection (`text` is the DB key), restore image bytes, and rewrite note image paths to the app's restored storage locations. Version 3 backups are gzip-compressed, binary-encrypted, and remain compatible with version 2 imports.
- [x] Create backup-only JPEG/PNG copies at quality 70 and at most 1600 × 1600. Original app-stored images remain unchanged; compression failures fall back to original bytes.

### Phase 2 — Editor accessibility and controls (implemented)
- [x] Add editor overflow action to view configured custom shortcuts and link to existing Settings configuration.
- [x] Add default editor font size (12–30 px) and paragraph/list spacing controls (0–20 px); apply via Quill default styles without rewriting stored delta formatting. Checkbox and bullet sizing follows paragraph font size.
- [x] Existing editor has 16 px body inset; retain it to preserve readable padding and line capacity. Scaling list markers is addressed by the default font style; test on target device for remaining clipping.
- [x] Increase the Bold toolbar icon/tap factor while leaving other controls compact.

### Phase 3 — Images and note lists (partially implemented)
- [x] Add Tiny (80×80) image size without removing existing options.
- [x] Image rendering uses the original PNG/file pixels over the themed editor surface, preserving alpha; no opaque fill is added behind valid images.
- [x] Image import preserves PNG alpha, copies formats not safely compressed unchanged, and falls back to the original file if compression is unavailable.
- [x] Add checkbox, trash, close, medical, timer, task, and inventory category icon options. Confirmation dialogs now visually prioritize affirmative actions and use destructive styling for delete.
- [x] Add per-category sort direction persisted alongside the selected sort; repeated selection toggles descending/ascending and shows an arrow.
- [ ] Manual note drag-reordering and list-row action-density redesign are deferred because sort persistence currently models only date/name/modified; avoid introducing a new database ordering model without clearer product expectations.

### Phase 4 — Navigation, activity, timer, polish (partially implemented)
- [x] Persist and expose one recently accessed note at the top of the Categories drawer, with a plain-text preview extracted from its Quill delta.
- [x] Reset the tapped note card's ripple after returning from the editor; covered by a widget regression test.
- [x] Group activity dropdown entries by base activity name so dose variants filter together; query matching remains case-insensitive and interprets `*` as a wildcard over action/name phrases such as `*start* zo 50mg`.
- [x] Timer display toggles start/pause when tapped, duplicate ticking is guarded, zero-duration timers finish immediately, and countdown completion is immediate. Background notification/timer persistence is deferred because it requires platform-specific notification permissions and dependencies.
- [x] Dialog polish and default charcoal appearance retained (the existing theme already uses a charcoal `#282828` scaffold background).
- [ ] Copy overlay artifact and app-icon scaling are deferred; neither was safely isolated without visual device verification or platform asset review.
- [x] Long-press an attachment row to share its image file or link/URL.

### Phase 5 — Validation and handoff
- [x] Full Flutter test suite passes (89 tests); targeted analysis of the changed image code and tests reports no issues.
- [x] Settings widget test passes at a Pixel 9a-sized logical viewport (~393×881, 2.75 DPR). No Android device or emulator is connected, so this is not a physical-device visual review.
- [x] `git diff --check` passes, including the CRLF-aware staged check.
- [x] PR opened against `dev`: https://github.com/chrisK00/notel/pull/4 (branch `copilot/notel-improvements`, initial commit `c639b68`).
- [ ] GitHub CI currently fails: workflow pins Flutter 3.24.5, while local validation used Flutter 3.32.7 and the code uses APIs unavailable in 3.24.5 (`CardThemeData`, `DialogThemeData`, and `Color.withValues`). Align supported Flutter version or make the implementation 3.24.5-compatible, then rerun CI.
- [ ] GitHub reports the PR as conflicted; local conflict resolutions and follow-up edits still need to be committed and pushed before the PR reflects them.
- [x] Keep this file as the continuation/handoff record; see status above for items intentionally deferred.

## Investigation notes
- Home note objects use truncated `displayText`; duplicate and template flows now load complete note content.
- Editor shortcut model and settings UI already exist; editor toolbar lives in `lib/note_page/note_text_toolbar.dart`.
- Background lifecycle events persist recovery drafts separately; explicit Save commits the note and clears its draft.
- Backup image collection reads the note body from the database and restores images to app storage paths.
- Work is intentionally staged: prioritize correctness/data preservation before optional visual enhancements. If any requested behavior requires new platform permissions/dependencies or risks data loss, document and defer rather than shipping a fragile implementation.
- Dependency resolution temporarily changed lockfile/generated Windows files; these side effects were reverted so they are not part of the requested feature patch.
