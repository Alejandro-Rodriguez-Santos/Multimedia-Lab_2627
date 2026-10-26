# ytsurf

Upstream: https://github.com/Stan-breaks/ytsurf
Author/project: Stan-breaks and ytsurf contributors.
Revision: `5f056b3ff77cbdf05bb057bcca527606c3d97030`.
License: GNU General Public License v3.0 (see LICENSE).

`client/youtube.py` adapts the `fetch_search_results` function in `ytsurf.sh`:
the YouTube results request, extraction of `ytInitialData`, recursive traversal
of `videoRenderer`, and projection of video identifiers, titles, authors and
durations. It is a Python adaptation, not the ytsurf executable or package.
Pagination, jq, shell UI, and ytsurf's player are not included. The adaptation
adds validation, yt-dlp fallback, cancellation via its caller, and temporary
audio preparation. This derived module is distributed under GPL-3.0; preserve
this notice and the accompanying license when redistributing it. Distribution
of a combined derivative must comply with GPL-3.0, including source provision.
