# Mendix CLI notes (0.9.0-beta, Mendix 11.18), found while writing the NEN rules

Each note names the failure it avoids.
- A script cannot print (`display`/`newline` give MML0007). Use `(show ...)` and run with `--lines-only --value`; piped output is otherwise the `(run ...)` datum and nothing parses.
- `mendix script run` files start with `(import (scheme base) (mendix))` (else MML1005).
- Scheme has no exceptions: one failing rule ends the run. `check.sh` runs all rules at once and, only on failure, reruns each alone, so one broken rule never hides the others' findings.
- `service-view` leaves the `(authentication)` clause out for an unauthenticated OData service (REST prints it empty). Read the `authenticationTypes` property instead; absent means none.
- `mendix app check --sarif` writes two runs (storage and diagnostics): read every run, not `runs[0]`.
- `mendix app check` reports 0 errors on an app full of security defects; its warnings catch a few. The NEN rules are what fail the build.
- `find-name` matches fuzzily: never use it to resolve a called flow; key a table on `qualified-name`.
- Reading `defaultValue` of a constant returns the real secret: never put it in a message.
- `create-microflow!` wants `(returns (list E))` in lower case; page text is `dynamic-text`.
- `diagnostics` needs a target argument; scripts are checked before they run, so the error shows up front.
- Bigger apps: pass `--output-limit`, `--time` and `--fuel` (defaults 18,000 characters and 60 s).
- `(posture-view)` reports strict mode as a finding only at Production; NEN003 fails on strict mode off at any level.
- The classic data grid's database source is `Pages$GridXPathSource`, which is NOT a subtype of `Pages$XPathSourceBase`: a rule that walks only XPathSourceBase misses every classic grid (NEN009 did until 2026-12-23). Use both (`nen-xpath-sources`).
- A page's nanoflow source holds the flow directly in `nanoflow`; a microflow source holds it in `microflowSettings -> microflow`. Reading `nanoflowSettings` returns #f silently.
- There is no `create-nanoflow!`: write `(create-microflow! 'M '(nanoflow Name ...))`.
- `create-consumed-rest-service!` refuses a literal credential (good). To plant one in a fixture, transform `authenticationScheme -> password` to `(Rest$StringValue (value "..."))` afterwards.
- `(named name list)` takes the name first; the other order fails with "elements must be a list of references".
- `create-document!` takes a module symbol (`'Zorg`) as place, not the domain model unit ("A DomainModel holds no ..."). A published SOAP service is `WebServices$PublishedWebService` with `versionedServices -> WebServices$VersionedService (headerAuthentication None|UsernamePassword|Custom)`; there is no high-level form for it.
- Raw widget data works in `add-widget!` (`'(Pages$DataGrid ... (controlBar (Pages$GridControlBar (items (Pages$DataGridExportToExcelButton ...)))))`), but widget constructors such as `action-button` are procedures: call them unquoted.
- Password hashing is `(setting 'hashAlgorithm)` (RuntimeSettings: BCrypt SSHA256 SHA256 MD5); `set-setting!` changes it. `strictPageUrlCheck` sits on ProjectSecurity.
- `set-properties!` on a module sets `fromAppStore` without reading its documents: how the fixture fakes a Marketplace module.
- Data grid 2 has no export button of its own: export is a nanoflow calling the JavaScript action `DataWidgets.Export_To_Excel`; its widgetId is `com.mendix.widget.web.datagrid.Datagrid`.

## From building the NEN7513InzageLog module (2026-12-23)
- A step inside a loop body needs a label, such as `(r1 change-variable ...)`; without it the run is refused.
- `(goto n)` is not a step: end a branch with `(end)` or point the decision at an explicit `(nn merge)`, else "falls through into branch target".
- Unnumbered steps such as `(error)` are read as the label "error"; a second one fails with "label used twice". Number them.
- An error end event on the main flow fails with CE0710. Fail-closed logic goes in a before-commit event handler that returns false.
- `create-export-mapping!` will not take a view and generates a `Root` entity: build from the structure, then `set-mapping!` to the real entity and `remove-element!` the `Root`.
- `(folders m)` returns path strings, not references; use `(folder 'M "Path")`.
- `set-page!` takes exactly 2 arguments. `association-source` needs the target entity as its second argument. `open-link-action` takes a literal address.
- A microflow with applyEntityAccess on cannot fill a member the role may only read; do it in a sub-microflow without entity access ("Write access denied" otherwise).
- `mendix script run` persists nothing without `(save!)`.
- Strict mode disables `mx.data` in browser tests: test through the UI or replay captured `/xas/` requests.
- `app-query` only works in the session that ran `start-app!`, not against an app started with `mendix app run`.
- The CDN has no MxBuild 11.12 for osx-arm64: build and run an 11.18 copy; the module package itself stays 11.12.
- Documentation text containing `[NEN7513]` makes the harness treat the entity as dossier data; describe the log module without that literal.

## From the acceptance runner (2026-12-23)
- A page URL with an object parameter needs `{Patient/Id}`, not `{Id}` (else CE5601).
- `change-variable` on an object parameter fails with CE8408.
- `mendix app run` has no port option: build a portable package (`mendix app build`) and start it with `bin/start` on a chosen port.
- The runtime admin API `update_admin_user` sets any user's password (tests set passwords from env vars this way).
- Demo users with `'generate` create users without a password in the model; only ever on a throwaway copy, never in the real app.

## From the ZorgDemo integration test (2026-12-23)
- Scripts cannot read the environment (MML1011), and `import-module!` paths resolve against the shell's working directory, not the .mpr: cd to the repo root first.
- A one-to-one association to `Administration.Account` is refused (MML5008): use a reference owned by your own entity.
- `div` returns a decimal: `toString(x div 12 + 1)` gave "1.08…" and silently left records unlinked; use `floor()`. `millisecondsBetween` is decimal too: wrap in `round()` (CE0844).
- A data-source microflow that creates a non-persistent helper with entity access on disables every input when the role has no create right: keep such flows without entity access.
- OQL `SELECT ID` comes back as `module$entity.ID`: alias it.
- `mendix script repl` works as a test driver (each result ends with `step N |`; `MX_<Module>_<Constant>` env vars set constants). Scheduled events do not run locally: start them with `run-microflow!`.
- While any session has the app open, opening a copy in another folder is refused: the lock follows the app, not the path.
- `(where "...")` nested inside `(from ...)` in a retrieve step is dropped silently; make it a sibling: `(retrieve X (from E) (where "...") (first))` (2026-12-23).

## App lock and copies (2026-12-27, CLI 0.9.0-beta)
- A process that opens an app writes `<App>.mpr.lock` (JSON with `ProcessId`); a second process gets "The app at '...' is already open in another process (<pid>). Opening an app more than once is not supported". A copy of the folder that includes the `.lock` file is refused the same way; a copy without it opens fine (read-only checks: `checks/check.sh` does this). The lock file stays after the process ends; a stale pid does not block.
- Constants: `(transform! 'Module.Const (lambda (r) (with r 'defaultValue "x")))` sets the default value (used by `tools/acceptance --const` on its throw-away copy).
- Published REST operations: `(part service 'resources)` -> `(part resource 'operations)` with `path` and `microflow`; the HTTP method is not exposed as `httpMethod`/`method` (use `service-view`). Microflow retrieves: `Microflows$DatabaseRetrieveSource` `entity`, `xPathConstraint`, `range` -> `singleObject`. Page attribute bindings: `(descendants page 'DomainModels$AttributeRef)` -> `attribute`.

## Field encryption probes (2026-12-27, CLI 0.9.0-beta)
- String attribute length: `(property (property attr 'type) 'length #f)` is `#f` for the default 200 (also for `(Tekst String)` without a length) and a number otherwise; NEN036 treats `#f` as 200.
- Index attributes: `(part index 'attributes)` -> `'attribute` is a reference (`#<ref Zorg.Patient.BSNHash>`); take `qualified-name` before comparing strings.
- Attribute documentation: `(set-documentation! 'Zorg.Patient.BSN "...")` works on attributes; read back with `(property attr 'documentation)`.
- Sort on a microflow retrieve: `(descendants retrieveSource 'DomainModels$AttributeRef)` -> `'attribute` = `Zorg.Patient.BSN`. Call arguments: `Microflows$MicroflowCallParameterMapping` with `'parameter` (`Module.Flow.Param`) and `'argument` (expression text).
- A constant of an imported (Marketplace) module is refused outside `(allow-marketplace-writes (transform! ...))`; `tools/acceptance --const` wraps it (throw-away copy only).
- Encryption module 11.1.3 (installed app): constants `EncryptionKey` (no default), `LegacyEncryptionKey`, `EncryptionPrefix` (`{AES3}`), `LogNode`; microflows `Encrypt`(Plain), `Decrypt`(Encrypted; returns a non-encrypted input unchanged with a warning); Java actions `EncryptString`(value, key, prefix), `DecryptString`(value, key, prefix, legacyKey). Community Commons 11.5.2: `GenerateHMAC_SHA256`(key, valueToEncrypt) -> hex.
- `before commit` handler: `(add-event-handler! 'Zorg.Patient 'before 'commit 'Zorg.BCo_Patient_Versleutel)`; a `java-action` step: `(java-action CommunityCommons.GenerateHMAC_SHA256 (key "@Zorg.BlindIndexKey") (valueToEncrypt "$Norm") (result Hash))`.

## From the balie-app repair round and NEN043 (2026-12-30/31, CLI 0.9.0-beta)
- `insert-step!` and `change-step!` take the numbers `microflow-view` shows, not the labels of `create-microflow!`; work bottom-up.
- Java action object parameter: `(Afdeling (Object Module.Entiteit))`; microflow parameter: `(parameter Afdeling Module.Entiteit)`.
- `set-microflow!` resets "Apply entity access" to the default.
- `set-page!` gives MML5003 on a page with an existing Data grid 2.
- A self-calling microflow with a new parameter needs an empty version with that parameter first.
- `create-java-action!` writes an action that throws; the app builds anyway, so fill the user code in the same step.
- The HTTP method of a Call REST is `httpConfiguration -> newHttpMethod` (default Post), not `httpMethod`; a consumed REST operation's method is `Rest$RestOperation method -> httpMethod`.
- Data grid 2 settings read with `(widget-value w key)` -> `primitiveValue` (`pagination`, `showNumberOfRows`, `pageSize`); a popup page's close action is `popupOnCloseAction` (default `Pages$CancelChangesClientAction`).

