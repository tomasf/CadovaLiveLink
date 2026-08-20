# Cadova Live Link

The live link is an IPC connection between [Cadova](https://github.com/tomasf/Cadova) and [Cadova Viewer](https://github.com/tomasf/CadovaViewer) to speed up the edit-rebuild-look loop: instead of waiting for Cadova to write a 3MF file and Viewer to notice and re-parse it from disk, Cadova pushes the built mesh and material data directly to a locally-running Viewer over a Unix domain socket, and Viewer updates its display immediately. The 3MF file is still always written as normal; the live link is purely a fast path on top of it, and macOS-only.

This package provides the shared wire protocol (`CadovaLiveLinkCore`) plus two products built on top of it: `CadovaLiveLinkClient` for the sending side (Cadova) and `CadovaLiveLinkHost` for the receiving side (Cadova Viewer).
