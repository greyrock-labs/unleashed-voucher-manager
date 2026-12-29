# Changelog

## [2.0.0] - 2026-12-29

### Features

- Publish images for linux/amd64 only (#13) (**breaking:** images are no longer published for linux/arm64. Build from source on an arm64 host instead.)

### Bug Fixes

- **deps:** Update tool rust (1.100.1 ➔ 1.101.0) (#6)
- **deps:** Update Rust crate reqwest (0.13.5 ➔ 0.13.6) (#11)

## [1.0.8] - 2026-12-28

### Bug Fixes

- **deps:** Update Rust crate tokio (1.55.0 ➔ 1.55.1) (#106)

## [1.0.7] - 2026-12-21

### Bug Fixes

- **deps:** Update Rust crate tokio (1.54.2 ➔ 1.55.0) (#93)

## [1.0.6] - 2026-12-17

### Bug Fixes

- **deps:** Update dependency next (16.5.2 ➔ 16.5.3) (#75)
- **deps:** Update tool node (26.15.0 ➔ 26.15.1) (#79)

## [1.0.5] - 2026-12-16

### Bug Fixes

- **deps:** Update Rust crate serde (1.0.229 ➔ 1.0.230) (#45)
- **deps:** Update Rust crate chrono (0.4.45 ➔ 0.4.46) (#50)
- **deps:** Update Rust crate roxmltree (0.21.2 ➔ 0.21.3) (#51)
- **deps:** Update Rust crate tokio (1.54.1 ➔ 1.54.2) (#52)
- **deps:** Update tokio-tracing monorepo (#61)
- **deps:** Update dependency next (16.5.1 ➔ 16.5.2) (#62)
- **deps:** Update tool node (26.14.0 ➔ 26.15.0) (#53)

## [1.0.4] - 2026-12-08

### Bug Fixes

- **deps:** Update Rust crate serde_json (1.0.154 ➔ 1.0.155) (#35)
- **deps:** Update Rust crate serde_json (1.0.155 ➔ 1.0.156) (#37)
- **deps:** Update Rust crate serde_json (1.0.156 ➔ 1.0.157) (#38)
- **deps:** Update dependency next (16.5.0 ➔ 16.5.1) (#41)

## [1.0.3] - 2026-12-02

### Bug Fixes

- **deps:** Update tool rust (1.100.0 ➔ 1.100.1) (#28)
- **deps:** Update tool node (26.13.1 ➔ v26.14.0) (#29)
- **deps:** Update dependency next (16.4.6 ➔ 16.5.0) (#32)

## [1.0.2] - 2026-11-30

### Bug Fixes

- **frontend:** Keep the kiosk QR code full size on narrow screens (#25)

## [1.0.1] - 2026-11-21

### Bug Fixes

- **deps:** Update react monorepo (#3)

## [1.0.0] - 2026-11-20

### Features

- **backend:** Parse the Unleashed guest list
- **backend:** Build and validate Unleashed guest pass creates
- **backend:** Add an Unleashed admin session with re-login
- **backend:** Map guest passes to vouchers and rolling rules
- **backend:** Replace the UniFi client with Unleashed
- **frontend:** Adapt voucher creation, display and gating to Unleashed
- **frontend:** Use the RUCKUS dog for the logo, QR code and icons

### Bug Fixes

- **backend:** Back off at startup, survive DST midnights, redact the password
- **backend:** Say why the controller could not be reached
- **frontend:** Explain rejected creates and keep Custom Create consistent
- **backend:** Refuse an unusable URL or rolling duration at startup
- **backend:** Confirm deletes against the guest list
- **frontend:** Dim disabled form fields
