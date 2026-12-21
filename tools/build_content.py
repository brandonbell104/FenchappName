#!/usr/bin/env python3
"""Builds App/Resources/words.json and the bundled pictures from open data.

Ranking: Lexique 3.83 film-subtitle frequencies (New, Brysbaert, Veronis &
Pallier, 2007), summed over every inflected form of a word. Departures from the
raw ranking are listed one by one in data/curation.psv. Meanings, picture
choices and memory hooks come from data/glosses-*.psv; example sentences from
Tatoeba, with data/sentences.psv holding hand-picked replacements.
"""
import collections, csv, glob, json, os, re, shutil, sys, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "tools", "sources")
DATA = os.path.join(ROOT, "data")
OUT = os.path.join(ROOT, "App", "Resources")
COUNT = 2000


def psv(path, n):
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if line and not line.startswith("#"):
            parts = line.split("|")
            assert len(parts) == n, f"{path}: {line}"
            yield parts


num = lambda s: float(s.strip('"').replace(",", ".") or 0)

# ---------------------------------------------------------------- inputs
rows = list(csv.DictReader(open(f"{SRC}/Lexique383.txt", encoding="cp1252", newline=""),
                           delimiter="\t", quoting=csv.QUOTE_NONE))
gloss = {}
for p in sorted(glob.glob(f"{DATA}/glosses-*.psv")):
    for w, g, e, h in psv(p, 4):
        assert w not in gloss, w
        gloss[w] = (g, e, h.strip())
merge, exclude, rename = {}, {}, {}
for kind, a, b in psv(f"{DATA}/curation.psv", 3):
    {"merge": merge, "exclude": exclude, "rename": rename}[kind][a] = b


def lig(s):
    for a, b in (("oeil", "œil"), ("coeur", "cœur"), ("soeur", "sœur"), ("oeuvre", "œuvre"),
                 ("oeuf", "œuf"), ("voeu", "vœu")):
        s = s.replace(a, b)
    return s


def headword(lemma):
    lemma = merge.get(lemma, lemma)
    return rename.get(lemma, lemma)


# ---------------------------------------------------------------- ranking
freq = collections.Counter()
form_lemma = collections.defaultdict(collections.Counter)   # form -> headword -> freq
byform = collections.defaultdict(list)
for r in rows:
    # Lexique credits "je suis" to "suivre"; it is overwhelmingly "être".
    if r["1_ortho"] == "suis" and r["3_lemme"] == "suivre":
        r["3_lemme"] = "être"
    f = num(r["9_freqfilms2"])
    h = headword(r["3_lemme"])
    freq[h] += f
    form = lig(r["1_ortho"].lower())
    form_lemma[form][h] += f + 0.001
    byform[form].append(r)

ranked = [w for w, _ in freq.most_common() if w not in exclude]
words = ranked[:COUNT]
missing = [w for w in words if w not in gloss]
if missing:
    sys.exit(f"No gloss for: {missing}")
rank = {w: i for i, w in enumerate(words, 1)}

# ---------------------------------------------------------------- sound
IPA = {"a": "a", "i": "i", "y": "y", "u": "u", "o": "o", "O": "ɔ", "e": "e", "E": "ɛ", "°": "ə",
       "2": "ø", "9": "œ", "5": "ɛ̃", "1": "œ̃", "@": "ɑ̃", "§": "ɔ̃", "j": "j", "8": "ɥ", "w": "w",
       "p": "p", "b": "b", "t": "t", "d": "d", "k": "k", "g": "ɡ", "f": "f", "v": "v", "s": "s",
       "z": "z", "S": "ʃ", "Z": "ʒ", "m": "m", "n": "n", "N": "ɲ", "G": "ŋ", "l": "l", "R": "ʁ", "x": "x"}
SAY = {"a": "ah", "i": "ee", "y": "ew", "u": "oo", "o": "oh", "O": "o", "e": "ay", "E": "eh", "°": "uh",
       "2": "eu", "9": "eu", "5": "aⁿ", "1": "uⁿ", "@": "ahⁿ", "§": "ohⁿ", "j": "y", "8": "w", "w": "w",
       "S": "sh", "Z": "zh", "N": "ny", "G": "ng", "R": "r", "x": "kh"}


def ipa(phon):
    return "".join(IPA[c] for c in phon)


def say(syll):
    parts = ["".join(SAY.get(c, c) for c in s) for s in syll.split("-") if s]
    if len(parts) > 1:
        parts[-1] = parts[-1].upper()          # French stresses the last syllable
    return "-".join(parts)


# ---------------------------------------------------------------- grammar labels
H_ASPIRE = {"haine", "hasard", "héros", "haut", "honte", "huit"}
PLURAL = {"cheveux", "vacances", "toilettes", "lunettes", "félicitations", "gens"}
# Used without an article, or where the article changes the meaning ("le lundi" = every Monday).
NO_ARTICLE = {"maman", "papa", "minuit", "midi", "fiston", "lundi", "jeudi", "vendredi", "samedi", "dimanche"}
VOWELS = "aeiouyàâéèêëîïôûùœh"
POS = {"NOM": "noun", "VER": "verb", "AUX": "verb", "ADJ": "adjective", "ADV": "adverb", "PRE": "preposition",
       "CON": "conjunction", "ONO": "interjection", "PRO": "pronoun", "ART": "article"}
pos_override = dict(psv(f"{DATA}/pos.psv", 2))


PHON = {"ce": ("s°", "s°")}


def describe(w):
    entries = [r for r in byform[w] if headword(r["3_lemme"]) == w] or byform[w]
    if not entries:
        return None
    tally = collections.Counter()
    for r in entries:
        tally[r["4_cgram"].split(":")[0]] += num(r["7_freqlemfilms2"]) + 0.001
    if gloss[w][0].startswith("to ") and "VER" in tally:
        pos = "VER"
    else:
        nonverb = {k: v for k, v in tally.items() if k not in ("VER", "AUX")} or tally
        pos = max(nonverb, key=nonverb.get)
    chosen = [r for r in entries if r["4_cgram"].startswith(pos)]
    best = max(chosen, key=lambda r: num(r["9_freqfilms2"]))
    label = POS[pos]
    gender = ""
    if pos == "NOM":
        g = collections.Counter()
        for r in chosen:
            g[r["5_genre"]] += num(r["9_freqfilms2"]) + 0.001
        gender = max(g, key=g.get)
    if w in pos_override:
        v = pos_override[w].split(",")
        label, gender = v[0], (v[1] if len(v) > 1 else "")
    article = ""
    if label == "noun":
        if w in NO_ARTICLE:
            article = ""
        elif w in PLURAL:
            article = "les"
        elif w[0] in VOWELS and w not in H_ASPIRE:
            article = "l’"
        else:
            article = {"m": "le", "f": "la", "": "le/la"}[gender]
    phon, syll = PHON.get(w, (best["2_phon"], best["23_syll"]))
    return phon, syll, label, gender, article


nouns = {w for w in words if (describe(w) or ("", "", ""))[2] == "noun"}

# ---------------------------------------------------------------- sentences
BAD = re.compile(r"\b(sex\w*|rape\w*|suicid\w*|kill\w*|murder\w*|naked|nude|breast\w*|whore|bitch\w*|damn\w*|"
                 r"fuck\w*|shit\w*|ass|asshole\w*|hell|nazi\w*|hitler|jew\w*|muslim\w*|islam\w*|allah|gay|lesbian\w*|"
                 r"negro\w*|slut\w*|bastard\w*|penis|vagina|drunk\w*|drugs?|heroin|cocaine|corpse|hang(ed)? himself|"
                 r"shot|stab\w*|god damn|crap|piss\w*|terroris\w*|trump|israel\w*|palestin\w*|fat|ugly|virgin\w*|"
                 r"torture\w*|slave\w*|pregnant|abortion|gun|weapon\w*|die|dead|kiss\w*|bra|panties|boobs?|sperm|"
                 r"condom\w*|prostitut\w*|orgasm\w*|erect\w*|horny|pervert\w*|communis\w*|condemn\w*)\b", re.I)
TOPICAL = {"tuer", "mort", "mourir", "meurtre", "tueur", "arme", "drogue", "juif", "gay", "enfer", "diable", "gros",
           "esclave", "vierge", "enceinte", "cadavre", "assassin", "assassiner", "meurtrier", "pistolet", "fusil",
           "revolver", "flingue", "embrasser", "torturer", "condamner", "nu", "moche", "maudit", "couteau", "mortel",
           "crever", "suivre", "alcool", "poitrine", "balle", "tirer", "sacré", "tir", "coup", "abattre"}
HARD_BAD = re.compile(r"\b(sex\w*|rape\w*|suicid\w*|nude|breasts?|whore|bitch\w*|fuck\w*|shit\w*|ass|asshole\w*|nazi\w*|"
                      r"hitler|allah|lesbian\w*|negro\w*|slut\w*|bastard\w*|penis|vagina|cocaine|heroin|orgasm\w*|boobs?|"
                      r"condom\w*|prostitut\w*|horny|hang(ed)? himself|kill yourself|kill myself)\b", re.I)
STOP = set("a an the to be of in on at for with and or it is as by up do so us me my he i you your his her its we they "
           "this that se formal informal plural masculine feminine casual slang time out what not something someone "
           "from about person place get go let have".split())
NAMES = re.compile(r"\b(Tom|Mary|Marie|John|Jean|Bill|Ken|Boston|Jack|Jim|Mike|Bob|Paul|Alice|Kate|Jane|Betty|Nancy|"
                   r"George|Australie|Boston|Yumi|Sami|Layla|Ziri|Thomas)\b")
tok_re = re.compile(r"[^\W\d_]+(?:[-’'][^\W\d_]+)*[’']?|\d+")


def tiles(fr):
    """Display tiles for a sentence: words with their punctuation removed."""
    out = []
    for chunk in fr.replace("\u202f", " ").replace("\xa0", " ").split():
        c = chunk.strip(".,;:!?…«»\"“”()–—")
        if c and c != "-":
            out.append(c)
    return out


def parts(tile):
    """Lookup forms inside one tile: l'homme -> l', homme; dis-moi -> dis, moi."""
    t = tile.lower().replace("’", "'")
    if t in form_lemma:
        return [t]
    m = re.match(r"^(qu|jusqu|lorsqu|puisqu|quelqu|presqu|[cdjlmnst])'(.+)$", t)
    if m:
        return [m.group(1) + "'"] + parts(m.group(2))
    if "-" in t:
        return [p for p in t.split("-") if p and p != "t"]
    return [t]


ELIDED = {"qu'": "que", "j'": "je", "c'": "ce", "m'": "me", "n'": "ne", "t'": "te", "s'": "se", "l'": "le", "d'": "de",
          "jusqu'": "jusque", "lorsqu'": "lorsque", "puisqu'": "puisque"}


def lemma_of(p):
    if p in ELIDED:
        return ELIDED[p]
    c = form_lemma.get(p)
    return c.most_common(1)[0][0] if c else None


def keywords(w):
    g = re.sub(r'"[^"]*"\s*=', " ", gloss[w][0])
    return [k for k in re.findall(r"[a-z]+", g.lower()) if k not in STOP and len(k) > 1]


IRREG = {"go": "went gone goes going", "say": "said", "do": "did done", "make": "made", "see": "saw seen", "take": "took taken",
         "come": "came", "speak": "spoke", "think": "thought", "find": "found", "leave": "left", "give": "gave", "know": "knew known",
         "keep": "kept", "hold": "held", "feel": "felt", "lose": "lost", "write": "wrote written", "eat": "ate eaten",
         "drink": "drank", "sit": "sat seated", "buy": "bought", "sell": "sold", "bring": "brought", "fall": "fell fallen",
         "sleep": "slept", "become": "became", "begin": "began begun", "forget": "forgot", "tell": "told", "win": "won",
         "send": "sent", "understand": "understood", "hear": "heard", "steal": "stole stolen", "fly": "flew", "drive": "drove",
         "sing": "sang", "swim": "swam", "lie": "lied lay", "run": "ran", "break": "broke broken", "throw": "threw", "teach": "taught",
         "catch": "caught", "build": "built", "spend": "spent", "choose": "chose", "hide": "hid hidden", "wake": "woke",
         "child": "children", "man": "men", "woman": "women", "foot": "feet", "tooth": "teeth", "person": "people", "life": "lives",
         "pay": "paid", "meet": "met", "lend": "lent", "wear": "wore", "dig": "dug", "bite": "bit bitten", "draw": "drew drawn",
         "freeze": "froze", "grow": "grew", "shake": "shook", "ring": "rang", "lead": "led", "fight": "fought", "wife": "wives",
         "live": "living", "die": "dying", "mouse": "mice", "knife": "knives", "can": "could able", "must": "have should"}


def supports(w, en):
    toks = re.findall(r"[a-z]+", en.lower())
    for k in keywords(w):
        forms = set(IRREG.get(k, "").split()) | {k}
        stem = k[:-1] if k.endswith(("e", "y")) and len(k) > 3 else k
        for t in toks:
            if t in forms or (len(stem) >= 3 and t.startswith(stem) and len(t) <= len(k) + 3):
                return True
    return False


cands = collections.defaultdict(list)
seen = set()
wordset = set(words)
for line in open(f"{SRC}/fra.txt", encoding="utf-8"):
    en, fr, attr = line.rstrip("\n").split("\t")
    fr = fr.replace("\u202f", " ").replace("\xa0", " ").replace("'", "’").strip()
    fr = re.sub(r"\s*([?!;:])", r" \1", fr).replace("? !", "?!")
    if fr in seen or HARD_BAD.search(en):
        continue
    ts = tiles(fr)
    if not 2 <= len(ts) <= 9 or len(en) > 60 or re.search(r"\d", fr) or re.search(r"[.!?] \S", fr):
        continue
    seen.add(fr)
    lem = [[lemma_of(p) for p in parts(t)] for t in ts]
    flat = [l for x in lem for l in x]
    ranks = [rank.get(l, 9000 if l is None or l not in exclude else 99999) for l in flat]
    if max(ranks) >= 99999:
        continue
    m = re.search(r"#\d+ \(.*?\) & #(\d+) \((.*)\)$", attr)
    base = 0.0
    if NAMES.search(fr):
        base -= 6
    base -= abs(len(ts) - 5) * 0.8
    if BAD.search(en):
        base -= 40
    for i, (t, ls) in enumerate(zip(ts, lem)):
        for p in set(parts(t)):
            for l in form_lemma.get(p, {}):
                if l in wordset:
                    cands[l].append((base, fr, en, i, m.group(1), m.group(2), p, ranks))
        for p in parts(t):
            if p in ELIDED and ELIDED[p] in wordset:
                cands[ELIDED[p]].append((base, fr, en, i, m.group(1), m.group(2), p, ranks))

manual = collections.defaultdict(list)
if os.path.exists(f"{DATA}/sentences.psv"):
    for w, fr, en in psv(f"{DATA}/sentences.psv", 3):
        assert w in rank, f"sentences.psv: {w} is not one of the {COUNT} words"
        manual[w].append((fr.replace("'", "’"), en))
blocked = {l.strip() for l in open(f"{DATA}/blocked-sentences.txt", encoding="utf-8") if l.strip() and l[0] != "#"} \
    if os.path.exists(f"{DATA}/blocked-sentences.txt") else set()


def target_index(w, fr):
    if " " in w:                                            # "parce que", "la plupart": blank the key word
        w = max(w.split(), key=len)
        return next(i for i, t in enumerate(tiles(fr)) if t.lower() == w)
    for i, t in enumerate(tiles(fr)):
        ps = parts(t)
        if t.lower() == w or any(p == w or w in form_lemma.get(p, {}) or ELIDED.get(p) == w for p in ps):
            return i
    sys.exit(f"sentences.psv: '{w}' not found in: {fr}")


DET = set("le la les l' un une des du de d' mon ma mes ton ta tes son sa ses notre nos votre vos leur leurs ce cet cette ces "
          "en à au aux par sans quel quelle quels quelles aucun aucune chaque pour avec sous sur deux trois autre bon "
          "bonne petit petite grand grande nouveau nouvelle belle beau quelques plusieurs premier première".split())


def noun_use(fr, i, p):
    """True if form p in tile i follows a determiner, so 'la marche' passes and 'tu marches' does not."""
    flat = []
    for j, t in enumerate(tiles(fr)):
        flat += [(j, q) for q in parts(t)]
    k = next(k for k, (j, q) in enumerate(flat) if j == i and q == p)
    return k > 0 and flat[k - 1][1] in DET


def verb_twin(w, p):
    """The verb that shares form p with a noun or adjective, if any ('marche' / marcher)."""
    return any(r["4_cgram"] in ("VER", "AUX") for r in byform[p]) and not gloss[w][0].startswith("to ")


used, picked, weak = collections.Counter(), {}, []
for w in words:
    r0 = rank[w]
    scored = []
    for base, fr, en, i, fid, who, p, ranks in cands[w]:
        if fr in blocked:
            continue
        if w in nouns and verb_twin(w, p) and not noun_use(fr, i, p):
            continue
        s = base
        if w in TOPICAL and BAD.search(en):
            s += 40
        ok = supports(w, en)
        dominant = form_lemma[p].most_common(1)[0][0] == w if p in form_lemma else True
        s += (14 if ok else 0) + (0 if dominant else -12) + (5 if p == w else 0)
        over = [x for x in ranks if x > max(r0, 300)]        # words the learner has not met yet
        s -= 2.0 * len(over) + (6 if any(x >= 9000 for x in ranks) else 0)
        s -= 9 * used[fr]
        scored.append((s, ok, dominant, fr, en, i, fid, who))
    scored.sort(key=lambda x: (-x[0], zlib.crc32(x[3].encode())))   # stable, not alphabetical
    out = [dict(fr=fr, en=en, t=target_index(w, fr)) for fr, en in manual[w]]
    for s, ok, dom, fr, en, i, fid, who in scored:
        if len(out) >= 3:
            break
        mine = set(tiles(fr.lower()))
        if any(len(mine & o) / len(mine | o) > 0.55 for o in (set(tiles(x["fr"].lower())) for x in out)):
            continue                                        # near-duplicate of one already chosen
        if s < -8 or (not ok and not dom) or any(o["fr"] == fr or o["en"] == en for o in out):
            continue
        if not ok and len(out) >= 1:
            continue
        out.append(dict(fr=fr, en=en, t=i, id=int(fid), by=who))
        used[fr] += 1
        if not ok and len(out) == 1:
            weak.append(w)
    picked[w] = out

# ---------------------------------------------------------------- pictures
os.makedirs(f"{OUT}/Pictures", exist_ok=True)
for f in glob.glob(f"{OUT}/Pictures/*"):
    os.remove(f)


def picture(emoji):
    if not emoji:
        return ""
    name = "-".join(f"{ord(c):x}" for c in emoji)
    bare = "-".join(f"{ord(c):x}" for c in emoji if c != "\ufe0f")
    for n in (name, bare, bare + "-fe0f"):
        if os.path.exists(f"{SRC}/emoji/{n}.webp"):
            shutil.copy(f"{SRC}/emoji/{n}.webp", f"{OUT}/Pictures/{bare}.webp")
            return bare
    lost.append(emoji)
    return ""


# ---------------------------------------------------------------- output
phon_forms = collections.defaultdict(collections.Counter)
for r in rows:
    phon_forms[r["2_phon"]][lig(r["1_ortho"].lower())] += num(r["9_freqfilms2"])
lost, result, cumulative = [], [], 0.0
SPECIAL = {"la plupart": ("laplypaR", "la-ply-paR", "pronoun", "", "")}
for w in words:
    d = SPECIAL.get(w) or describe(w)
    if d is None:
        sys.exit(f"No Lexique entry for {w}")
    phon, syll, label, gender, article = d
    g, e, h = gloss[w]
    cumulative += freq[w]
    same = [f for f, v in phon_forms[phon].most_common(12) if f != w and v >= 0.5 and f not in exclude][:8]
    result.append(dict(id=rank[w], fr=w, en=g, pos=label, g=gender, art=article, ipa=ipa(phon), say=say(syll),
                       pic=picture(e), hook=h, alt=same, cov=round(cumulative / 1e6, 4), s=picked[w]))

for e in "🐓🎉💪":                                          # used by the app's own screens
    assert picture(e), e
json.dump(result, open(f"{OUT}/words.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
n = collections.Counter(len(r["s"]) for r in result)
print(f"{len(result)} words cover {result[-1]['cov']:.1%} of film dialogue; first 100: {result[99]['cov']:.1%}")
print("sentences per word:", dict(n), "| pictures:", sum(1 for r in result if r["pic"]), "| hooks:", sum(1 for r in result if r["hook"]))
if lost:
    print("pictures not in the set:", " ".join(sorted(set(lost))))
if "--review" in sys.argv:
    print("no sentence:", [r["fr"] for r in result if not r["s"]])
    print("homographs:")
    for w in words:
        if len([1 for h, v in form_lemma[w].items() if v > 1]) > 1:
            print(f"{w}|{gloss[w][0]}|" + " / ".join(o["fr"] + " = " + o["en"] for o in picked[w] if "id" in o))
    print("nogender:", [r["fr"] for r in result if r["pos"] == "noun" and not r["g"]])
    print("unconfirmed:"); [print(f"{w}|{gloss[w][0]}|{picked[w][0]['fr']}|{picked[w][0]['en']}") for w in weak]
