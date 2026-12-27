# RustXNG integration status

RustXNG is not installed in this workspace: there is no RustXNG binary, source
directory, container definition, or Docker command available. The backend has
no RustXNG endpoint contract or configured service URL. Fixturely therefore
does not send searches or match data to an assumed RustXNG service.

Before adding the integration, provide the installed service or its official
deployment and API documentation. Then add a backend-only adapter with a
configured base URL, authenticated service-to-service access if required,
strict source-domain allowlisting, robots/terms-aware retrieval, request
timeouts, bounded caching, and provenance/confidence fields. Flutter must only
receive normalized results through the Fixturely backend. Search results must
remain supplemental and must never overwrite valid structured provider data.

Until that service is available, match detail fallback uses the existing
TheSportsDB public endpoint and ESPN's public soccer summary endpoint. Both are
best-effort and may omit event, statistics, or lineup fields for a particular
match; the app labels unavailable information instead of filling it in.
