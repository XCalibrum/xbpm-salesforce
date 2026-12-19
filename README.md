# XBPM for Salesforce

Run XBPM processes from Salesforce. The **XBPM Process Launcher** Lightning Web Component lists the processes your
XBPM marks as *Available in: Salesforce*, asks for their parameters, starts a run with the current record as
context and follows it to the result.

*Polski opis niżej.*

## How it works

- Every user signs in to XBPM once with their own XBPM account (External Credential with a per user principal,
  OAuth 2.0 browser flow with PKCE, no client secret and no certificate). XBPM then checks that user's access to
  every process and run, exactly as in the XBPM app.
- Apex calls XBPM only through the Named Credential `XBPM`. No address, token or secret is in the code.
- The record is read in user mode (`WITH USER_MODE` through `Database.queryWithBinds`): only fields the user may see
  are sent. Object and field names come from the schema describe, never from input.
- Salesforce calls XBPM from its cloud, so XBPM needs a public HTTPS address (for example the XBPM Cloudflare
  bridge with the external API paths turned on).

## What is inside

| Path | What |
|------|------|
| `lwc/xbpmProcessLauncher` | the component (record page, app page, home page, utility bar) |
| `applications/XBPM`, `tabs/XBPM_Home`, `flexipages` | ready Lightning app *XBPM*: launcher tab with recent accounts, account page with the launcher |
| `classes/XbpmClient` | callouts to `/api/ext/v1` (process list, start, run state) |
| `classes/XbpmLauncherController` | Aura endpoints for the component, record context |
| `authproviders/XBPM`, `externalCredentials/XBPM`, `namedCredentials/XBPM` | sign in to XBPM |
| `objects/XBPM_Setting__mdt`, `customMetadata/XBPM_Setting.Default` | settings: Named Credential, poll interval, record fields, sign in page |
| `permissionsets/XBPM_User` | access for users (no profile changes) |
| `labels`, `translations-pl` | English labels and the Polish translation |

## Setup

1. **XBPM.** Settings, System tab, External apps: turn on the external API and the Salesforce channel, enter the
   public XBPM address and the callback of the `xbpm-salesforce` client:
   `https://<your-domain>.my.salesforce.com/services/authcallback/XBPM`. In each process you want in Salesforce
   tick *Available in: Salesforce* and choose the field that gets the record data.
2. **Addresses.** In `authproviders/XBPM.authprovider-meta.xml` replace `https://xbpm.example.com` with the public
   XBPM address (authorize page `/oauth/authorize`, token `/api/ext/oauth/token`). Do the same in
   `namedCredentials/XBPM.namedCredential-meta.xml`.
3. **Deploy.**
   ```
   sf project deploy start --source-dir force-app --target-org <alias> --test-level RunLocalTests
   ```
   Polish labels (after you add Polish in Translation Workbench):
   `sf project deploy start --source-dir translations-pl --target-org <alias>`.
4. **Users.** Assign the permission set *XBPM User*. Each user opens the sign in page from
   `XBPM_Setting.Default` (Settings, External Credentials) and signs in to XBPM once.
5. **Try it.** Open the app *XBPM* from the App Launcher. Its first tab runs processes without a record, and every
   account opened in this app has the launcher beside its details. To use the launcher in your own apps drop
   *XBPM Process Launcher* on a record page, an app page, the home page or the utility bar in Lightning App Builder.

Record fields sent as context are set in `XBPM_Setting.Default`, one object per line, for example
`Account: Name, Industry`. Without a line for an object only its name field goes.

## Development

```
npm install
npm test            # Jest for LWC
npm run lint
npm run validate    # sf project deploy validate with RunLocalTests (needs a default org)
```

Apex tests use `HttpCalloutMock` (`XbpmCalloutMock`) and never call XBPM.

## License

Apache License 2.0, see `LICENSE`. Copyright 2026 Calibrum.

---

# XBPM dla Salesforce

Uruchamianie procesów XBPM z Salesforce. Komponent **XBPM Process Launcher** pokazuje procesy, które w XBPM mają
*Dostępny w: Salesforce*, pyta o parametry, uruchamia przebieg z bieżącym rekordem jako kontekstem i pokazuje wynik.

- Każdy użytkownik loguje się raz swoim kontem XBPM (External Credential na użytkownika, OAuth 2.0 w przeglądarce
  z PKCE, bez sekretu i certyfikatu). XBPM sprawdza jego dostęp do każdego procesu i przebiegu.
- Apex woła XBPM tylko przez Named Credential `XBPM`, bez adresów i sekretów w kodzie.
- Rekord jest czytany w trybie użytkownika: do XBPM trafiają tylko pola, które użytkownik widzi.
- Salesforce woła XBPM ze swojej chmury, więc XBPM potrzebuje publicznego adresu HTTPS (np. most Cloudflare).

Wdrożenie: kroki 1 do 5 wyżej. W XBPM włącz API zewnętrzne i kanał Salesforce, wpisz adres zwrotny
`https://<twoja-domena>.my.salesforce.com/services/authcallback/XBPM`, podmień `https://xbpm.example.com`
w Auth Provider i Named Credential, wdroż `force-app`, nadaj użytkownikom Permission Set *XBPM User* i otwórz
aplikację *XBPM* z App Launchera: pierwsza karta uruchamia procesy bez rekordu, a każde konto otwarte w tej
aplikacji ma komponent obok szczegółów. We własnych aplikacjach komponent dodaje się w Lightning App Builder. Polskie etykiety są w `translations-pl` (wymagają polskiego
w Translation Workbench).
