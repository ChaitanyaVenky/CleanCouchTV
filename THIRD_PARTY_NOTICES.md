# Third-party notices

CleanCouchTV includes code from the projects below, each under the MIT License. Their full license texts are kept next to the code they cover.

| Folder | Project | Copyright | License file |
|---|---|---|---|
| `cleanyourtv/` | [CleanYourTV](https://github.com/Gathin23/cleanyourtv) (tools and tested debloat lists, commit b3ba652f) | © 2026 Gathin and contributors | [cleanyourtv/LICENSE](cleanyourtv/LICENSE) |
| `couchtv/` | [Couch TV](https://github.com/Seagey/couch-tv) (TV home installer and settings reader, release 0.13.20, commit 82ea9a14) | © 2026 Seagey and contributors | [couchtv/LICENSE](couchtv/LICENSE) |

The Couch TV home screen app itself (`couch-tv-home.apk`) is not stored in this repository. `setup.sh` downloads the official signed build from the Couch TV GitHub releases and verifies its SHA-256 checksum before installing it.

Changes made here: files were copied unmodified except for line-ending normalization (CRLF to LF). Upstream tests, add-ons, the CleanYourTV launcher, translations, images and the platforms other than Android TV were left out.
