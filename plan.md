# Notel improvement plan

Updated: 2026-12-24

## Goal and constraints
Improve the requested editing, navigation, list, activity, timer, image, and visual details without regressing existing behavior or changing the design direction unexpectedly. Work in small, testable groups; add/adjust tests alongside behavior. Keep the final PR reviewable and report implemented/deferred items explicitly.

## Repository baseline
- Flutter/Dart app, workspace: `/home/elm/ck/notel`.
- Working tree was clean at inspection. Checked-out branch is `dev` tracking `origin/dev` (not `main` as supplied repository metadata suggested); latest commit `cc0ca1e wip`.
- No existing `plan.md` found.
- Existing tests cover many individual features, but `restore_active_note_test.dart` and `auto_backup_test.dart` appear to assert behaviors/payload version that may not match the implementation. Verify before relying on them.

## Work items and status

### Phase 1 — Correctness and recovery (implemented)
- [x] Fix duplicate-from-list/template to load complete source note content, not the truncated home preview; add a full-body duplicate regression test.
- [x] Refresh home image preview immediately after saving/editing a note by copying the first-image path into the provider's existing note entry.
- [x] Save body and title transactionally on app background; track active note for crash recovery and last accessed note for navigation. Explicit Save/back confirmation remain.
- [x] Background saves now detect edits made during a write, repeat until current, and clear transient search/comment highlighting before persisting.
- [x] Fix embedded-image backup collection (`text` is the DB key), restore image bytes, and rewrite note image paths to the app's restored storage locations. Existing payload version remains 2.
- [ ] Image payload compression/downscaling is deferred: lossy conversion could damage transparent assets and there is no image-processing dependency today.

### Phase 2 — Editor accessibility and controls (implemented)
- [x] Add editor overflow action to view configured custom shortcuts and link to existing Settings configuration.
- [x] Add default editor font size (12–30 px) and paragraph/list spacing controls (0–20 px); apply via Quill default styles without rewriting stored delta formatting. Checkbox and bullet sizing follows paragraph font size.
- [x] Existing editor has 16 px body inset; retain it to preserve readable padding and line capacity. Scaling list markers is addressed by the default font style; test on target device for remaining clipping.
- [x] Increase the Bold toolbar icon/tap factor while leaving other controls compact.

### Phase 3 — Images and note lists (partially implemented)
- [x] Add Tiny (80×80) image size without removing existing options.
- [x] Image rendering uses the original PNG/file pixels over the themed editor surface, preserving alpha; no opaque fill is added behind valid images.
- [x] Add checkbox, trash, close, medical, timer, task, and inventory category icon options. Confirmation dialogs now visually prioritize affirmative actions and use destructive styling for delete.
- [x] Add per-category sort direction persisted alongside the selected sort; repeated selection toggles descending/ascending and shows an arrow.
- [ ] Manual note drag-reordering and list-row action-density redesign are deferred because sort persistence currently models only date/name/modified; avoid introducing a new database ordering model without clearer product expectations.

### Phase 4 — Navigation, activity, timer, polish (partially implemented)
- [x] Persist and expose one recently accessed note at the top of the Categories drawer.
- [ ] Home-navigation flash remains unresolved; no safe isolated repro was established during this pass.
- [x] Group activity dropdown entries by base activity name so dose variants filter together; query matching remains case-insensitive and interprets `*` as a wildcard over action/name phrases such as `*start* zo 50mg`.
- [x] Timer display toggles start/pause when tapped, duplicate ticking is guarded, zero-duration timers finish immediately, and countdown completion is immediate. Background notification/timer persistence is deferred because it requires platform-specific notification permissions and dependencies.
- [x] Dialog polish and default charcoal appearance retained (the existing theme already uses a charcoal `#282828` scaffold background).
- [ ] Copy overlay artifact and app-icon scaling are deferred; neither was safely isolated without visual device verification or platform asset review.
- [x] Long-press an attachment row to share its image file or link/URL.

### Phase 5 — Validation and handoff
- [x] Format edited Dart files, check changed source diagnostics, and run `git diff --check`.
- [x] Activity query unit tests pass (2). Database-backed tests are blocked by missing system `libsqlite3.so`; tests importing flutter_quill fail to compile because the installed Flutter SDK added `TextInputClient.onFocusReceived`, which pinned flutter_quill 9.5.15 does not implement. These environment/dependency baseline failures are reported, not asserted as passing.
- [x] PR opened against `main`: https://github.com/chrisK00/notel/pull/4 (branch `copilot/notel-improvements`, initial commit `c639b68`).
- [x] Keep this file as the continuation/handoff record; see status above for items intentionally deferred.

## Investigation notes
- Home note objects use truncated `displayText`; duplication currently persists it as full content. The new-from-template flow may share this defect.
- Editor shortcut model and settings UI already exist; editor toolbar lives in `lib/note_page/note_text_toolbar.dart`.
- `NoteBasePage._saveOnAppBackground()` is currently a no-op; active-note setting keys exist but appear unused.
- Backup image collection likely reads a mismatched note-content key; restore path portability needs verification.
- Work is intentionally staged: prioritize correctness/data preservation before optional visual enhancements. If any requested behavior requires new platform permissions/dependencies or risks data loss, document and defer rather than shipping a fragile implementation.
- Dependency resolution temporarily changed lockfile/generated Windows files; these side effects were reverted so they are not part of the requested feature patch.
