# Deux Mille

An iPhone app that teaches the 2,000 most used words of spoken French: hear them, say them, picture
them and use them in sentences. No spelling tests, grammar drills, accounts or ads.

**To release it, follow [docs/SHIPPING.md](docs/SHIPPING.md).**

| Where | What |
|---|---|
| `App/` | SwiftUI app (iOS 17+), its generated resources and UI tests |
| `Packages/FrenchCore/` | Lessons, spaced repetition, speech matching. No UI; tested on Linux |
| `data/` | Hand-edited inputs: meanings, memory hooks, extra sentences, exclusions with reasons |
| `tools/` | Builds `App/Resources` from open data, and the audio |
| `backend/` | Cloudflare Worker that makes AI pictures while keeping the OpenAI key private |
| `docs/` | Support page, privacy policy, screenshots, release guide |

## How the words were chosen

`tools/build_content.py` ranks words by film-subtitle frequency in
[Lexique 3.83](http://www.lexique.org) (New, Brysbaert, Veronis and Pallier, 2007), adding up all
forms of each word. `data/curation.psv` lists every exclusion and merge with its reason: swear words,
sexual words, names and subtitle noise. The final 2,000 cover about 84% of the words in that corpus,
and the first 100 about 60%.

## Rebuilding

```bash
tools/fetch_sources.sh
```

```bash
python3 tools/build_content.py
```

Audio is tied to word numbers and sentence positions. Pushing a changed `words.json` starts the Audio
workflow, which records again only what changed.

The Xcode project is generated with `xcodegen generate`. CI builds the app, plays through whole
lessons in the simulator and refreshes `docs/screenshots`.

## Licenses

Word list and frequencies: adapted from Lexique, CC BY-SA 4.0. Sentences: mostly
[Tatoeba](https://tatoeba.org), CC BY 2.0 FR, credited one by one in `words.json`. Pictures:
[Fluent Emoji](https://github.com/microsoft/fluentui-emoji), MIT. Voice: generated with
[Supertonic 3](https://github.com/supertone-inc/supertonic), OpenRAIL-M.
