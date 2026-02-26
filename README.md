# Camera360 (iOS)

SwiftUI iOS app for guided 360 capture with server-side stitching.

## Current Scope

- Guided capture by yaw/pitch target grid.
- Auto-shot + manual shot fallback.
- Scene persistence on device (`Application Support/scenes/<scene_id>`).
- Scene summary with frame previews and reshoot selection.
- Upload as `application/zip` (`manifest.json` + `images/*.jpg`).
- Polling stitch status (`pending|processing|done|failed`).

## Project Structure

- `Camera360/App` - app-level coordinator/routing.
- `Camera360/Core` - models/math.
- `Camera360/Features` - UI flows:
  - `Capture`
  - `SceneSummary`
  - `UploadStatus`
- `Camera360/Services` - camera, motion, persistence, API client, ZIP builder.

## Backend Contract Used by App

- `POST /api/pano/stitch`
  - `Content-Type: application/zip`
  - response: `{ "job_id": "..." }`
- `GET /api/pano/stitch/{job_id}`
  - response fields: `status`, `progress`, `message`, `result_url`, `preview_url`, `width`, `height`

Current app base URL is hardcoded in:
- `Camera360/App/AppCoordinator.swift`
  - `http://10.210.100.100:3000`

## iOS Network Notes

Project is configured for local HTTP backend:

- ATS exception for `10.210.100.100`
- `NSAllowsArbitraryLoadsInLocalNetworking = YES`
- `NSLocalNetworkUsageDescription` is set

If device still cannot upload:
1. Reinstall app (to re-trigger permission prompts), or
2. Enable `Settings -> <App> -> Local Network`.

## Build

Open in Xcode and run on real device:

- Project: `Camera360.xcodeproj`
- Scheme: `Camera360`
- Target iOS: `26+`

Note: CI/sandbox `xcodebuild` may fail on preview macro plugin; run from Xcode locally.

## Upload Flow Test

1. Start backend API + worker.
2. Capture scene (or open saved scene).
3. Go to Summary -> `Upload` -> `Start`.
4. Verify status transitions and open `result_url`.

If app shows `NSURLErrorDomain -1011`, backend likely returned non-2xx (check server logs/body).

## Important Backend Env

Set this on backend so links open from device:

- `PUBLIC_BASE_URL=http://10.210.100.100:3000`

If backend returns `localhost` in `result_url`, update `PUBLIC_BASE_URL` and restart server/worker.
