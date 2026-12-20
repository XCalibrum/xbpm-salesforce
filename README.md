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
| `lwc/xbpmFormattedText` | the result in Markdown, drawn without HTML |
| `applications/XBPM`, `tabs/XBPM_Home`, `flexipages` | ready Lightning app *XBPM*: launcher tab with recent accounts, account page with the launcher |
| `classes/XbpmClient` | callouts to `/api/ext/v1` (process list, start, run state) |
| `classes/XbpmLauncherController` | Aura endpoints for the component, record context |
| `authproviders/XBPM`, `externalCredentials/XBPM`, `namedCredentials/XBPM` | sign in to XBPM |
| `objects/XBPM_Setting__mdt`, `customMetadata/XBPM_Setting.Default` | settings: Named Credential, poll interval, record fields, sign in page |
| `permissionsets/XBPM_User` | access for users (no profile changes) |
| `labels`, `translations-pl` | English labels and the Polish translation |
| `install.cmd`, `install.ps1`, `install.sh` | the installer |

## Install

You need the [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`) and the public HTTPS
address of your XBPM. Download or clone this repository and run the installer from its folder:

| System | Run |
|--------|-----|
| Windows | double click `install.cmd`, or `.\install.ps1` in PowerShell |
| macOS, Linux | `./install.sh` |

It asks for the XBPM address and an org alias (a new alias opens the Salesforce sign in page, with a question
about a sandbox), then:

1. deploys a copy of the project with your XBPM address in the Auth Provider and the Named Credential (the files
   in the folder stay as they are) and runs the XBPM Apex tests,
2. deploys the Polish labels if Polish is on in Translation Workbench (otherwise only warns),
3. gives you the permission set *XBPM User*,
4. prints the callback address for XBPM and opens the XBPM sign in page when XBPM has it.

Without questions, for example for several orgs:

```
.\install.ps1 -XbpmUrl https://xbpm.firma.pl -TargetOrg prod -Users anna@firma.pl,jan@firma.pl
./install.sh --url https://xbpm.firma.pl --org prod --users anna@firma.pl,jan@firma.pl
```

`-CheckOnly` / `--check-only` only checks the deploy and the tests and changes nothing (useful before
production), `-Sandbox` / `--sandbox` signs in to a sandbox, `-NoBrowser` / `--no-browser` skips the browser.

Then:

1. **XBPM.** Settings, System tab, External apps: turn on the external API and the Salesforce channel and enter the
   callback the installer printed, `https://<your-domain>.my.salesforce.com/services/authcallback/XBPM`. In each
   process you want in Salesforce tick *Available in: Salesforce* and choose the field that gets the record data.
2. **Users.** Every user needs the permission set *XBPM User* (`-Users` in the installer, or Setup, Permission
   Sets) and signs in to XBPM once: Settings, External Credentials, *XBPM*, Allow access.
3. **Try it.** Open the app *XBPM* from the App Launcher. Its first tab runs processes without a record, and every
   account opened in this app has the launcher beside its details. To use the launcher in your own apps drop
   *XBPM Process Launcher* on a record page, an app page, the home page or the utility bar in Lightning App Builder.

### Without the installer

Replace `https://xbpm.example.com` with the XBPM address in `authproviders/XBPM.authprovider-meta.xml` (authorize
page `/oauth/authorize`, token `/api/ext/oauth/token`) and `namedCredentials/XBPM.namedCredential-meta.xml`, then:

```
sf project deploy start --source-dir force-app --target-org <alias> --test-level RunLocalTests
sf project deploy start --source-dir translations-pl --target-org <alias>
sf org assign permset --name XBPM_User --target-org <alias>
```

## Results

The component shows the result as XBPM writes it, in Markdown: headings, lists, tables, code, quotes, bold,
italic and links. It is drawn from parsed data, never as HTML, so markup in an answer stays text; only http(s) and
mailto addresses become links, and links to XBPM screens (`/runs/...`) go to your XBPM. An error of a failed run
is shown as plain text.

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

Instalacja: potrzebny jest Salesforce CLI (`sf`) i publiczny adres XBPM. Na Windows uruchom `install.cmd`
(dwuklik) albo `.\install.ps1`, na macOS i Linux `./install.sh`. Instalator pyta o adres XBPM i alias organizacji
(nowy alias otwiera logowanie do Salesforce), wdraża kopię projektu z tym adresem i testami Apex XBPM, polskie
etykiety (jeśli polski jest włączony w Translation Workbench), nadaje Ci Permission Set *XBPM User* i wypisuje adres
zwrotny do wpisania w XBPM. Opcje: `-XbpmUrl`, `-TargetOrg`, `-Users`, `-Sandbox`, `-CheckOnly` (tylko sprawdzenie,
bez zmian w organizacji), `-NoBrowser`; w `install.sh` odpowiednio `--url`, `--org`, `--users`, `--sandbox`,
`--check-only`, `--no-browser`.

Potem w XBPM (Ustawienia, System, Aplikacje zewnętrzne) włącz API zewnętrzne i kanał Salesforce, wpisz adres
zwrotny `https://<twoja-domena>.my.salesforce.com/services/authcallback/XBPM` i zaznacz w procesach
*Dostępny w: Salesforce*. Każdy użytkownik z Permission Set *XBPM User* loguje się raz do XBPM (Ustawienia,
External Credentials, XBPM, Allow access). Aplikacja *XBPM* w App Launcherze: pierwsza karta uruchamia procesy
bez rekordu, a każde konto otwarte w tej aplikacji ma komponent obok szczegółów. We własnych aplikacjach komponent
dodaje się w Lightning App Builder.

Wynik procesu komponent pokazuje sformatowany (Markdown: nagłówki, listy, tabele, kod, pogrubienia, linki), bez
wstawiania HTML z odpowiedzi.
