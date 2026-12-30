# Vendored lara core — provenance

This directory is vendored from **Eld3rly/lara-f2** (Better lara-f2),
tag `v2.0.4-build124`, commit `88988af7f093bb41cf368d3e28e91504414978ac`
— the exact build verified working on the owner's iPhone 17 Pro
(`iPhone18,1`) / iOS 27.2.1. It contains the MTE deferred ANE model
unload guard and the 42-bit wide-VA aperture handling that A19 Pro
hardware needs.

Upstream: https://github.com/Eld3rly/lara-f2
Fork of Ping-2o/lara-f2, itself a fork of rooootdev/lara.

Included here:
- `kexploit/` — the full kernel R/W + post-exploit core as shipped in
  build124 (libkrw ANE F2 backend, Terminus runtime, signed-profile
  offsets, VFS overwrite). FontBox only *exposes* the VFS font
  overwrite path in its UI; no file manager / MobileGestalt / decrypt
  features are wired up.
- `headers/`, `lib/choma/` — XPF/ChOma headers the core compiles against.
- `lib/libxpf.dylib` — embedded XPF library (stored base64, decoded at
  build time; same for the `.hwx` ANE templates under `kexploit/`).
- `RemoteProfileUpdater.swift`, `SceneResume.swift`, `RespringView.swift`
  — profile fetch/verify, lifecycle resume helper and the respring
  overlay, copied from the same tag.
- `LICENSE` (AGPL-3.0) and `licenses/` — upstream license texts,
  including Terminus GPL-3.0 notices under `kexploit/`.

FontBox as a whole is distributed under AGPL-3.0; see `LICENSE` at the
repository root.
