# AGENTS.md

Guidelines for future coding passes in this repo.

## Product Constraints

- Do not do local panorama stitching in iOS.
- App must upload ZIP package to backend and poll job status.
- Preserve scene persistence and ability to reopen/upload saved scenes.

## UX Constraints

- Capture screen must stay usable on real device:
  - no control overlap with safe areas,
  - clear target guidance,
  - no blocking overlays above back/close controls.
- Scene Summary:
  - `Back` should return to source route (setup if opened from saved list, capture if opened from capture flow),
  - reshoot action must be separate from navigation.

## Networking Rules

- Backend contract:
  - `POST /api/pano/stitch` as `application/zip`
  - `GET /api/pano/stitch/{job_id}` polling
- Keep manifest payload in snake_case expected by backend.
- Avoid changing URL contract fields (`job_id`, `result_url`, etc.).

## File/Architecture Rules

- Keep app code split by layers:
  - `App`, `Core`, `Features`, `Services`.
- Do not reintroduce legacy top-level experimental files.
- Any change to capture/motion logic should include quick manual device test notes in PR/commit message.

## Safety Notes

- CoreMotion permission warnings for managed preferences plist are system-side and not app blockers.
- If upload fails with `-1011`, inspect backend HTTP status/body before changing client networking.
