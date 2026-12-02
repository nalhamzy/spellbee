"""Builds the SpellBee spelling website into docs/ (served by GitHub Pages).

Run from anywhere:  python -X utf8 tools/site/build_site.py
The words, meanings, sentences and facts come from the app's own Dart files, and
the recordings from its bundled audio, so the site and the app never disagree.
Only the words that are free in the app are published.
"""
import collections
import html
import json
import os
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / 'docs'
BASE = 'https://nalhamzy.github.io/spellbee/'
PLAY = 'https://play.google.com/store/apps/details?id=com.idealai.spellbee'
APPLE = 'https://apps.apple.com/app/id6768096917'
BS = chr(92)


# ---------------------------------------------------------------- app data
def tokens(t):
    i = 0
    while i < len(t):
        c = t[i]
        if t.startswith('//', i):
            i = t.index('\n', i)
        elif c in '\'"':
            j, buf = i + 1, ''
            while t[j] != c:
                if t[j] == BS:
                    j += 1
                buf += t[j]
                j += 1
            yield ('s', buf)
            i = j + 1
        else:
            m = re.match(r'(\d+): \[', t[i:i + 8])
            if m:
                yield ('g', int(m.group(1)))
                i += m.end()
            elif t.startswith('Word(', i):
                yield ('W',)
                i += 5
            elif c in '),:':
                yield (c,)
                i += 1
            elif t.startswith('};', i):
                return
            else:
                i += 1


def body(name, head):
    t = (ROOT / 'lib/core/data' / name).read_text(encoding='utf-8')
    return t[t.index(head):]


def read_words(name, head):
    out, cur, args = collections.OrderedDict(), None, None
    for k in tokens(body(name, head)):
        if k[0] == 'g':
            cur = k[1]
            out[cur] = []
        elif k[0] == 'W':
            args = ['']
        elif args is not None and k[0] == 's':
            args[-1] += k[1]
        elif args is not None and k[0] == ',':
            args.append('')
        elif args is not None and k[0] == ')':
            parts = [x for x in args if x]
            assert len(parts) == 3, parts
            out[cur].append(parts)
            args = None
    return out


def read_facts():
    out, key, val = {}, None, ''
    for k in tokens(body('word_facts.dart', 'kWordFacts')):
        if k[0] == 's':
            if key is None:
                key = k[1]
            else:
                val += k[1]
        elif k[0] == ',' and key and val:
            out[key], key, val = val, None, ''
    if key and val:
        out[key] = val
    return out


WORDS = read_words('words_catalog.dart', 'kWordsCatalog')
BEE = read_words('bee_season_pack.dart', 'kBeeSeasonWords')
FACTS = read_facts()
AUDIO = json.loads((ROOT / 'assets/audio/phrases/voice_manifest.json').read_text(encoding='utf-8'))['texts']

assert sorted(WORDS) == list(range(1, 9)) and sum(map(len, WORDS.values())) == 360
assert sum(map(len, BEE.values())) == 500 and len(FACTS) > 50

# ---------------------------------------------------------------- pages
Level = collections.namedtuple('Level', 'n slug short title h1 intro tips')
LEVELS = [
    Level(1, 'spelling-bee-words/grade-1', '1st grade',
          'Spelling Bee Words for 1st Grade: 45 Words to Hear and Spell',
          'Spelling bee words for 1st grade',
          'Forty-five short words for kindergarten and first grade. Most are three letters with one short vowel, '
          'so a child can sound out every letter.',
          ['Say the word slowly and stretch it: c-a-t. Ask which sound comes first, next and last.',
           'Five new words a day is plenty at this age. Stop while it is still fun.',
           'Tree, moon and book use two letters for one sound. Teach those two letters as a pair.']),
    Level(2, 'spelling-bee-words/grade-2', '2nd grade',
          'Spelling Bee Words for 2nd Grade: 45 Words to Hear and Spell',
          'Spelling bee words for 2nd grade',
          'Forty-five second grade words. They bring in blends such as br, cl and st, vowel pairs such as ai and oa, '
          'and the silent e at the end of smile.',
          ['Group words by pattern: cloud, round, found and shout share ou.',
           'Cover the word, write it from memory, then check. Copying it out again teaches less.',
           'Ask the child to point at the letter that makes no sound in night or smile.']),
    Level(3, 'spelling-bee-words/grade-3', '3rd grade',
          'Spelling Bee Words for 3rd Grade: 45 Words to Hear and Spell',
          'Spelling bee words for 3rd grade',
          'Forty-five third grade words, mostly two syllables. Double letters and quiet vowels are where most '
          'mistakes happen, as in kitten, lantern and pencil.',
          ['Clap the syllables and spell one beat at a time: gar-den, mag-net.',
           'Words ending in an el or le sound, such as castle and turtle, need to be seen, not only heard.',
           'Keep a short list of missed words and start the next day with those.']),
    Level(4, 'spelling-bee-words/grade-4', '4th grade',
          'Spelling Bee Words for 4th Grade: 45 Words to Hear and Spell',
          'Spelling bee words for 4th grade',
          'Forty-five fourth grade words. This is where endings such as -ance, -ture and -ical appear, and where '
          'spelling by sound alone stops working.',
          ['Learn endings as blocks: capture and venture, magical and tropical.',
           'Ask for the meaning before spelling. Knowing decide helps with decision.',
           'Spell aloud as well as on paper. A real bee is spoken.']),
    Level(5, 'spelling-bee-words/grade-5', '5th grade',
          'Spelling Bee Words for 5th Grade: 45 Words to Hear and Spell',
          'Spelling bee words for 5th grade',
          'Forty-five fifth grade words, the level of many school spelling bees. Several hide a letter or use an '
          'unexpected vowel, such as mystery, jealousy and enormous.',
          ['Learn the -ous family together: enormous, ferocious, jealous, luminous.',
           'Look for a smaller word inside: commute, moisture, withdraw.',
           'Practice with the meaning only, with no sentence, to make it harder.']),
    Level(6, 'spelling-bee-words/middle-school', 'Middle school',
          'Middle School Spelling Bee Words: 45 Words With Audio',
          'Middle school spelling bee words',
          'Forty-five words for grades six to eight. Many are the classic traps adults miss too: embarrass, '
          'occurrence, privilege, conscience.',
          ['For each word, decide exactly where the trap is: two r and two s in embarrass, one l and one d... then check.',
           'Learn word parts. Con + science gives conscience.',
           'Mix old words in with new ones. A word is learned when you can spell it a week later.']),
    Level(7, 'hard-spelling-bee-words', 'Hard',
          'Hard Spelling Bee Words: 46 Words With Audio and Meanings',
          'Hard spelling bee words',
          'Forty-six hard words of the kind heard in later rounds. Many came through French, Greek or Latin, and '
          'knowing the language often explains the spelling.',
          ['Ask for the language of origin, as bee spellers do. French words often end in silent letters.',
           'Greek words spell the f sound ph and the k sound ch.',
           'Say the spelling in chunks with a pause between them: idio-syn-crasy.']),
    Level(8, 'hardest-words-to-spell', 'Hardest',
          'Hardest Words to Spell: 44 Words With Audio and Meanings',
          'The hardest words to spell',
          'Forty-four of the hardest words to spell in English, with a recording, the meaning and a sentence for '
          'each. Test yourself before you read the list.',
          ['Start with the parts. Onomatopoeia is onomato + poeia, from Greek.',
           'Long is not the same as hard. Gewgaw and quaff are short, but their sound gives little help.',
           'Write a tricky word three times with the trap letters in capitals.']),
]
LEVELS[5].tips[0] = ('For each word, decide exactly where the trap is, such as two r and two s in embarrass, '
                     'before you write it.')
BY = {l.n: l for l in LEVELS}
E = html.escape


def rel(path):
    return '../' * path.count('/') + ('../' if path else '') if path else ''


def play(campaign):
    ref = 'utm_source%3Dspelling-site%26utm_medium%3Dweb%26utm_campaign%3D' + campaign
    return PLAY + '&referrer=' + ref


NAV = [('', 'Practice'), ('spelling-bee-words', 'Words by grade'), ('mock-spelling-bee', 'Mock bee'),
       ('spelling-test', 'Make a test'), ('hardest-words-to-spell', 'Hardest words')]


def app_block(campaign, line):
    return f'''<section class="app noprint" aria-labelledby="app-h">
<h2 id="app-h">For grown-ups: SpellBee, the app</h2>
<p>{line}</p>
<p>No ads and no account. Free to start, with an optional paid plan. Lists and progress stay on your device.</p>
<div class="row"><a class="btn" href="{E(play(campaign))}">Google Play</a><a class="btn quiet" href="{APPLE}">App Store</a></div>
</section>'''


def page(path, title, desc, main, crumbs=(), ld=(), cls='', words=None):
    r = rel(path)
    url = BASE + (path + '/' if path else '')
    nav = ''.join(
        f'<a href="{r}{p + "/" if p else ("./" if not r else "")}"{" aria-current=page" if p == path else ""}>{t}</a>'
        for p, t in NAV)
    ld = list(ld)
    crumb_html = ''
    if crumbs:
        trail = [('', 'Spelling practice')] + list(crumbs)
        ld.append({'@context': 'https://schema.org', '@type': 'BreadcrumbList', 'itemListElement': [
            {'@type': 'ListItem', 'position': i + 1, 'name': t, 'item': BASE + (p + '/' if p else '')}
            for i, (p, t) in enumerate(trail)]})
        crumb_html = '<p class="crumb">' + ' / '.join(
            f'<a href="{r}{p + "/" if p else ""}">{E(t)}</a>' if i < len(trail) - 1 else E(t)
            for i, (p, t) in enumerate(trail)) + '</p>'
    ld_html = ''.join('<script type="application/ld+json">' + json.dumps(x, ensure_ascii=False).replace('<', BS + 'u003c')
                      + '</script>' for x in ld)
    data = ('<script type="application/json" id="words">'
            + json.dumps(words, ensure_ascii=False, separators=(',', ':')).replace('<', BS + 'u003c')
            + '</script>') if words else ''
    assert len(title) <= 70 and 70 <= len(desc) <= 165, (path, len(title), len(desc))
    doc = f'''<!doctype html>
<html lang="en" data-audio="{r}assets/audio/">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{E(title)}</title>
<meta name="description" content="{E(desc)}">
<link rel="canonical" href="{url}">
<link rel="icon" href="{r}assets/icon-192.png">
<meta property="og:type" content="website"><meta property="og:title" content="{E(title)}">
<meta property="og:description" content="{E(desc)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{BASE}assets/icon-512.png">
<meta name="theme-color" content="#fff7e9">
<link rel="stylesheet" href="{r}assets/site.css">
{ld_html}
</head>
<body{f' class="{cls}"' if cls else ''}>
<div class="wrap">
<nav class="main" aria-label="Main"><b>SpellBee</b>{nav}</nav>
{crumb_html}
{main}
<footer>
<p>The words, meanings and sentences are our own and are not from any official spelling bee list. Words use American spelling. Recordings are made with a computer voice.</p>
<p>No ads, cookies, accounts or tracking on this site. What you type stays in your browser. Sentences and your own words are read by your browser's voice, which in some browsers sends the text to the browser's maker.</p>
<p>© 2026 Ideal AI · <a href="{r}support.html">Support</a> · <a href="{r}privacy.html">Privacy</a></p>
</footer>
</div>
{data}
<script src="{r}assets/site.js" defer></script>
</body>
</html>
'''
    out = DOCS / path / 'index.html'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(doc, encoding='utf-8', newline='\n')
    return url


def rows(n):
    return [[w, d, e] + ([FACTS[w]] if w in FACTS else []) for w, d, e in WORDS[n]]


def patterns(n):
    """Facts about this list, counted from the list itself."""
    ws = [w for w, _, _ in WORDS[n]]
    out = []
    dbl = [w for w in ws if re.search(r'([a-z])\1', w)]
    if len(dbl) > 2:
        out.append(f'<b>Double letters ({len(dbl)}):</b> ' + ', '.join(dbl[:14]) + '.')
    for lab, rx in (('ph, ch or gh', r'ph|ch|gh'), ('Two vowels together', r'ea|ou|ai|oa|ie|ei|au|oo|ee')):
        hit = [w for w in ws if re.search(rx, w)]
        if len(hit) > 2:
            out.append(f'<b>{lab} ({len(hit)}):</b> ' + ', '.join(hit[:14]) + '.')
    lo, hi = min(ws, key=len), max(ws, key=len)
    out.append(f'<b>Shortest and longest:</b> {lo} ({len(lo)} letters) and {hi} ({len(hi)} letters).')
    return out


def level_card(l, r):
    return (f'<li><a href="{r}{l.slug}/"><b>{E(l.h1)}</b>'
            f'<span class="mute small">{len(WORDS[l.n])} words with audio</span></a></li>')


def build():
    urls = []
    # shared assets
    audio = DOCS / 'assets/audio'
    if audio.exists():
        shutil.rmtree(audio)
    audio.mkdir(parents=True)
    for n in WORDS:
        for w, _, _ in WORDS[n]:
            shutil.copyfile(ROOT / 'assets' / AUDIO[w], audio / f'{w.lower()}.mp3')
    for s in (192, 512):
        shutil.copyfile(ROOT / f'web/icons/Icon-{s}.png', DOCS / f'assets/icon-{s}.png')

    options = ''.join(f'<option value="{l.n}"{" selected" if l.n == 3 else ""}>{l.short}</option>' for l in LEVELS)
    every = {str(n): rows(n) for n in WORDS}

    # home
    main = f'''<header class="top"><h1>Spelling bee practice online</h1>
<p class="lead">Hear a word, read its meaning, type it. 360 words for 1st grade to championship level. Free, with no account.</p></header>
<section class="card"><div class="row noprint"><label for="level"><b>Grade</b></label><select id="level">{options}</select><button class="btn" id="start" type="button">Start ten words</button></div>
<div id="practice" hidden style="display:flex;flex-direction:column;gap:14px"></div>
<noscript><p>Practice needs JavaScript. The word lists below work without it.</p></noscript></section>
<section><h2>Word lists by grade</h2><ul class="grid">{''.join(level_card(l, '') for l in LEVELS)}</ul></section>
<section><h2>More ways to practice</h2><ul class="grid">
<li><a href="mock-spelling-bee/"><b>Mock spelling bee</b><span class="mute small">One miss ends it, and the words get longer</span></a></li>
<li><a href="spelling-test/"><b>Make a spelling test</b><span class="mute small">Type this week's school words, share or print them</span></a></li></ul></section>
<section><h2>How to practice for a spelling bee</h2><ul class="plain">
<li>Listen first. In a bee you hear the word, so practice hearing it, not reading it.</li>
<li>Ask for the meaning and the sentence. Both are part of a real bee, and both are on every word here.</li>
<li>Ten minutes a day beats an hour the night before.</li>
<li>Write down every miss and begin tomorrow with those words.</li></ul></section>
{app_block('home', 'The app adds spelling out loud, letter tiles, daily reviews of missed words, and 500 more words for grades 3 to 5 (most are in the paid plan).')}'''
    urls.append(page('', 'Spelling Bee Practice Online: Hear It, Spell It, Free | SpellBee',
                     'Free spelling bee practice online. Hear each word, read the meaning and sentence, and type it. '
                     '360 words by grade with no account and no ads.', main, words=every,
                     ld=[{'@context': 'https://schema.org', '@type': 'WebApplication', 'name': 'SpellBee spelling practice',
                          'url': BASE, 'applicationCategory': 'EducationalApplication', 'operatingSystem': 'Any',
                          'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'USD'}}]))

    # hub
    main = f'''<header class="top"><h1>Spelling bee words by grade</h1>
<p class="lead">Eight free lists, 360 words. Every word has a recording, a meaning and a sentence, and every list can be printed.</p></header>
<section><ul class="grid">{''.join(level_card(l, '../') for l in LEVELS)}</ul></section>
<section><h2>Which list should a child use?</h2>
<p>Start one grade below the child's own. If they spell eight of ten, move up. Grades are a guide: a keen third grader is often ready for the fifth grade list.</p></section>
{app_block('hub', 'Practice these lists by voice or with letter tiles, and review missed words on the right day.')}'''
    urls.append(page('spelling-bee-words', 'Spelling Bee Words by Grade: 360 Words With Audio | SpellBee',
                     'Spelling bee word lists for 1st to 5th grade, middle school and championship level. '
                     'Hear every word, read the meaning, test yourself or print.', main,
                     crumbs=[('spelling-bee-words', 'Words by grade')]))

    for l in LEVELS:
        depth = rel(l.slug)
        ws = rows(l.n)
        lis = ''.join(
            f'<li><button class="say" type="button" data-say="{E(x[0])}" aria-label="Hear word {i + 1}">Hear</button>'
            f'<div class="txt"><span class="w">{E(x[0])}</span><span>{E(x[1])}</span><span class="ex">{E(x[2])}</span>'
            + (f'<span class="fx">{E(x[3])}</span>' if len(x) > 3 else '') + '</div></li>'
            for i, x in enumerate(ws))
        near = [BY[n] for n in (l.n - 1, l.n + 1) if n in BY]
        extra = len(BEE.get(l.n, []))
        line = (f'The app has {extra} more {l.short} words in Bee Season (most are in the paid plan), plus spelling out loud and letter tiles.' if extra
                else 'The app adds spelling out loud, letter tiles and daily reviews of the words you miss.')
        main = f'''<header class="top"><h1>{E(l.h1)}</h1><p class="lead">{E(l.intro)}</p></header>
<section class="card noprint"><h2>Test yourself first</h2><div class="row"><button class="btn" id="start" type="button">Start ten words</button><span class="mute small">You will hear the word. Turn the sound on.</span></div>
<div id="practice" hidden style="display:flex;flex-direction:column;gap:14px"></div></section>
<section><h2>The {len(ws)} words</h2><div class="row noprint"><label><input type="checkbox" id="hide"> Hide the words</label><button class="say" type="button" data-print>Print the list</button></div>
<ol class="list">{lis}</ol></section>
<section class="noprint"><h2>Patterns in this list</h2><ul class="plain">{''.join(f'<li>{x}</li>' for x in patterns(l.n))}</ul></section>
<section class="noprint"><h2>How to practice these words</h2><ul class="plain">{''.join(f'<li>{E(t)}</li>' for t in l.tips)}</ul></section>
<section class="noprint"><h2>Next</h2><ul class="grid">{''.join(level_card(x, depth) for x in near)}<li><a href="{depth}mock-spelling-bee/"><b>Mock spelling bee</b><span class="mute small">One miss ends it</span></a></li></ul></section>
{app_block(l.slug.split('/')[-1], line)}'''
        crumbs = ([('spelling-bee-words', 'Words by grade')] if '/' in l.slug else []) + [(l.slug, l.h1)]
        sample = ', '.join(w[0] for w in ws[-12:] if len(w[0]) < 14)
        desc = f'{len(ws)} words with audio, meanings and sentences. Hear and spell each one, then print the list: '
        while len(desc + sample) > 158:
            sample = sample.rsplit(', ', 1)[0]
        urls.append(page(l.slug, l.title, desc + sample + '.', main, crumbs=crumbs, words={str(l.n): ws},
                         ld=[{'@context': 'https://schema.org', '@type': 'LearningResource', 'name': l.h1,
                              'url': BASE + l.slug + '/', 'learningResourceType': 'Word list and quiz',
                              'educationalLevel': l.short, 'inLanguage': 'en-US', 'isAccessibleForFree': True}]))

    # mock bee
    main = f'''<header class="top"><h1>Mock spelling bee</h1>
<p class="lead">You hear a word and type it. One miss ends the bee. Words get longer as you go, and spelling all 25 wins.</p></header>
<section class="card"><div class="row" id="setup"><label for="level"><b>Level</b></label><select id="level">{options}</select><button class="btn" id="bee-start" type="button">Start the bee</button></div>
<div id="practice" hidden style="display:flex;flex-direction:column;gap:14px"></div>
<noscript><p>The mock bee needs JavaScript.</p></noscript></section>
<section><h2>How a spelling bee works</h2><ul class="plain">
<li>The pronouncer says the word. You may hear it again.</li>
<li>You may ask for the meaning and for the word in a sentence.</li>
<li>In many bees a speller leaves after one wrong word. The last speller left wins.</li>
<li>Rules differ from bee to bee, so ask your school for its own.</li></ul></section>
<section><h2>Run a bee at home or in class</h2><p>One person reads from a <a href="../spelling-bee-words/">word list</a> with the words hidden from the spellers. Each speller gets one word a round. Use the recording if you are not sure how a word is said.</p></section>
{app_block('mock-bee', 'Practice every day with spelling out loud, letter tiles and reviews of the words you miss.')}'''
    urls.append(page('mock-spelling-bee', 'Mock Spelling Bee Online: One Miss Ends It | SpellBee',
                     'Play a free mock spelling bee online. Hear the word, its meaning and a sentence, then type it. '
                     'One miss ends the bee. Grades 1 to 5 and harder.', main,
                     crumbs=[('mock-spelling-bee', 'Mock spelling bee')], words=every))

    # own test
    main = f'''<header class="top"><h1>Make a spelling test</h1>
<p class="lead">Type this week's words. Your child hears each one and types it. Share the list with a link, or print a test with an answer page.</p></header>
<section class="card"><label for="own"><b>Your words</b></label>
<p class="mute small">One on each line, or separated by commas. Add a hint after = if you like, such as: bear = a large furry animal</p>
<textarea id="own" placeholder="because&#10;friend&#10;bear = a large furry animal" spellcheck="true"></textarea>
<p id="own-note" class="mute small" role="status"></p>
<div class="row"><button class="btn" id="own-start" type="button">Start the test</button><button class="btn quiet" id="own-share" type="button">Copy a link</button><button class="btn quiet" id="own-print" type="button">Print</button></div>
<input id="own-link" type="text" readonly hidden aria-label="Link to this list"></section>
<section class="card" id="practice" hidden></section>
<section><h2>Questions</h2><ul class="plain">
<li><b>Is it free?</b> Yes. There is no account and no limit on tests. A list can hold 50 words.</li>
<li><b>Where is my list kept?</b> Nowhere but this page and the link. The words are inside the link itself and are not sent to us. Keep children's names out of it.</li>
<li><b>Why does the voice sound different?</b> Your own words are read by your browser. The <a href="../spelling-bee-words/">grade lists</a> use our recordings.</li>
<li><b>Words that sound the same?</b> Add a hint, so a child knows whether you mean bear or bare.</li></ul></section>
<div id="sheet"></div>
{app_block('spelling-test', 'Keep your lists in one place and practice them by voice or with letter tiles.')}'''
    urls.append(page('spelling-test', 'Make a Spelling Test Online: Audio, Share or Print | SpellBee',
                     'Type your school spelling words and get a free online spelling test with audio. '
                     'Share it with a link or print it with an answer key. No account.', main,
                     crumbs=[('spelling-test', 'Make a spelling test')], cls='own-page'))

    (DOCS / 'sitemap.xml').write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        + ''.join(f'<url><loc>{u}</loc></url>\n' for u in urls) + '</urlset>\n', encoding='utf-8', newline='\n')
    return urls


def check(urls):
    """Broken links, missing files, words given away: fail the build."""
    seen_title, seen_desc = set(), set()
    for u in urls:
        p = u[len(BASE):]
        f = DOCS / p / 'index.html'
        t = f.read_text(encoding='utf-8')
        title = re.search('<title>(.*?)</title>', t).group(1)
        desc = re.search('name="description" content="(.*?)"', t).group(1)
        assert title not in seen_title and desc not in seen_desc, u
        seen_title.add(title)
        seen_desc.add(desc)
        assert t.count('<h1') == 1, u
        for href in re.findall(r'(?:href|src)="([^"#]+)"', t):
            if href.startswith('http'):
                continue
            target = Path(os.path.normpath(f.parent / html.unescape(href)))
            if href.endswith('/'):
                target /= 'index.html'
            assert target.exists(), (u, href)
        for s in re.findall(r'<script type="application/(?:ld\+)?json"[^>]*>(.*?)</script>', t, re.S):
            json.loads(s)
        assert 'scripps' not in t.lower(), u
    for n in WORDS:
        for w, d, _ in WORDS[n]:
            assert (DOCS / 'assets/audio' / f'{w.lower()}.mp3').stat().st_size > 1000, w
            assert not re.search(r'\b' + re.escape(w.lower()) + r'\b', d.lower()), (w, d)
    paid = {w for v in BEE.values() for w, _, _ in v}
    free = {w for v in WORDS.values() for w, _, _ in v}
    assert not paid & free


if __name__ == '__main__':
    made = build()
    check(made)
    print(len(made), 'pages,', sum(f.stat().st_size for f in (DOCS / 'assets').rglob('*') if f.is_file()) // 1024, 'KB of assets')
