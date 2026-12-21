# Getting Deux Mille onto the App Store

No Mac is needed: GitHub Actions builds, signs and uploads the app. You need the paid Apple
Developer membership you already use for your other apps.

## 1. Pages Apple must be able to open

Repository **Settings → Pages → Deploy from a branch**, pick this branch and the `/docs` folder.
Then check that both of these load:

- Support: <https://brandonbell104.github.io/FenchappName/>
- Privacy: <https://brandonbell104.github.io/FenchappName/privacy.html>

If you rename the repository or its account, change both links in `App/Sources/Settings.swift`.

## 2. App record

1. [Identifiers](https://developer.apple.com/account/resources/identifiers/list): add an App ID,
   explicit, `com.brandonbell.deuxmille`. No capabilities.
2. [App Store Connect](https://appstoreconnect.apple.com/apps): **New App**, iOS, English (U.S.),
   that bundle ID, SKU `deuxmille`. If the name is taken, pick another there and change
   `CFBundleDisplayName` in `project.yml` to match.

## 3. Secrets

Repository **Settings → Secrets and variables → Actions**. The first four can be the same values
as in youtube-downloader. The API key must have the **Admin** role.

| Secret | Value |
|---|---|
| `APPSTORE_ISSUER_ID` | the long ID above the key table in App Store Connect → Users and Access → Integrations |
| `APPSTORE_KEY_ID` | the key's 10-character ID |
| `APPSTORE_PRIVATE_KEY` | the whole `.p8` file |
| `APPLE_TEAM_ID` | your 10-character team ID |
| `APP_BUNDLE_ID` | `com.brandonbell.deuxmille` |

## 4. Free AI pictures for everyone (recommended before release)

Without this step the picture button appears only for people who enter their own OpenAI key.
The key lives on a small Cloudflare Worker (`backend/`), never in the app.

1. At [platform.openai.com](https://platform.openai.com), create a project with a **monthly budget
   limit**, then an API key. A ChatGPT subscription does not include API use. OpenAI may ask you to
   verify your organization before it allows its image models.
2. Add the secrets `OPENAI_API_KEY`, `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` (the last
   two can be the ones YearBarcode uses).
3. **Actions → Backend → Run workflow.** It prints an address ending in `workers.dev`. Opening
   that address plus `/health` should show `"ready":true`.
4. Add the repository **variable** (not secret) `PICTURE_SERVER_URL` with that address, starting
   with `https://`. The next TestFlight build uses it.
5. Before release, turn on the check that requests come from the real app: create a key with
   **DeviceCheck** at [Keys](https://developer.apple.com/account/resources/authkeys/list), add
   `DEVICECHECK_KEY_ID` and `DEVICECHECK_PRIVATE_KEY`, set `REQUIRE_DEVICE_CHECK = "true"` in
   `backend/wrangler.toml` and run the workflow again.

Limits are in `backend/wrangler.toml`: 5 pictures a day per phone, 200 a day in total. The total is
the ceiling on your bill; check [OpenAI's prices](https://openai.com/api/pricing/) for the current
cost of a low-quality 1024×1024 image and set the total to suit.

## 5. Voice

The app ships with a free computer-generated French voice for every word and sentence, so nothing is
needed here. To switch to ElevenLabs:

1. Take a **paid** plan (their free one does not allow commercial use). The whole app is about
   185,000 characters.
2. Pick a native French voice in their library, add it to your voices and copy its **voice ID**.
3. Create an API key and add it as the repository secret `ELEVENLABS_API_KEY`.
4. **Actions → Audio → Run workflow**, choose `elevenlabs` and paste the voice ID. The recordings are
   committed to this branch. If credits run out, run it again later and it continues.
5. Change the "Voice" section of `CreditsView` in `App/Sources/Views/SettingsView.swift`, then build.

The key is only used while recording and never goes into the app.

## 6. Build, then try it on your iPhone

**Actions → TestFlight → Run workflow.** The build appears in TestFlight a few minutes after it
finishes. The simulator has no microphone, so these are worth checking by hand:

- [ ] speak a word and a sentence; allow, then deny, the microphone
- [ ] listen to a dozen words and sentences; the voice was checked by software, not by a French speaker
- [ ] a lesson with the ring switch on silent, and with AirPods
- [ ] make, save and delete an AI picture; add your own photo
- [ ] the daily reminder arrives

## 7. Store listing

| Field | Text |
|---|---|
| Name | Deux Mille: 2000 French Words |
| Subtitle | Hear, say and remember French |
| Category | Education |
| Keywords | `vocabulary,learn,pronunciation,speak,common,frequency,flashcards,memory,mnemonic,travel,beginner` |
| Support URL | https://brandonbell104.github.io/FenchappName/ |
| Privacy Policy URL | https://brandonbell104.github.io/FenchappName/privacy.html |
| Copyright | 2026 and your name |
| Price | Free |

**Description**

> Learn the 2,000 French words people really use, in the order they matter.
>
> Deux Mille teaches the most common words of spoken French, ranked by researchers from 50 million
> words of film and television subtitles. The first 100 alone make up more than half of what
> you'll hear. All 2,000 cover about 84% of film dialogue.
>
> HEAR IT, SAY IT, USE IT
> • Every word and sentence is spoken aloud, at normal or slow speed
> • Speak and see whether you were understood
> • Practice each word in real sentences
> • No spelling tests and no grammar drills
>
> MAKE IT STICK
> • Pictures for more than 1,300 words
> • Memory hooks that link a word's sound to an image, known as the keyword method
> • Turn your own hook into a picture with AI, or add a photo
> • Reviews arrive just before you'd forget
>
> AT YOUR OWN PACE
> • Five new words a lesson, a few minutes each
> • Test out of what you already know
> • No accounts, no ads, no hearts to run out of
>
> Lessons work offline. AI pictures need a connection, and speaking exercises may need one.

**Screenshots.** The files in `docs/screenshots` are 1320 × 2868, the 6.9-inch size, taken from the
real app by CI. Suggested order: 11, 1, 2, 5, 7, 12, 9.

## 8. Questions App Store Connect asks

**App Privacy.** Data collected: yes.

| Type | Purpose | Linked to identity | Tracking |
|---|---|---|---|
| User Content → Other User Content (picture ideas) | App Functionality | No | No |
| Identifiers → Device ID (random install number) | App Functionality | No | No |

**Age rating.** Swear words and sexual words were left out, but the list plainly teaches everyday words
such as *vin* (wine), *cigarette*, *drogue* (drug) and *tuer* (to kill), some of them in sentences.
Answer "infrequent" for alcohol, tobacco and drug references, and "none" for the other content
questions. No web browsing, messaging, public user content, ads, gambling or purchases. If
asked about AI or generated content, answer yes: pictures are made from the user's own text, are
filtered, and are seen only by that user.

**Content rights.** Contains third-party content: yes, and you have the rights (credits are in the
app under Settings → Where the words come from).

**Encryption.** Already answered in the build.

**EU trader status.** Required to sell or offer apps in the EU; Apple asks once per account.

**Notes for App Review**

> No sign-in is needed. Speaking exercises use Apple's Speech framework and can be skipped with "I
> can't speak now".
>
> AI pictures: Words tab → any word → Make a picture. Before anything is sent, a screen names OpenAI,
> lists what is shared and asks for permission. Ideas are checked by OpenAI's moderation service, the
> server limits pictures per day, and saved AI pictures carry a "Report this picture" link. Pictures
> stay on the user's device and are not shared with other users.
>
> The optional OpenAI key field in Settings is for people who want more than the daily free pictures.
> It unlocks no other content and nothing is sold in the app.

Then attach the build and choose **Add for Review**.
