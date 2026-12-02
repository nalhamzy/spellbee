/* Spelling practice for the SpellBee website. No cookies, no analytics, no accounts.
   Everything a child types stays in this page; best runs stay in this browser. */
(function () {
  'use strict';

  var $ = function (id) { return document.getElementById(id); };
  var el = function (tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  };
  var store = {
    get: function (k) { try { return JSON.parse(localStorage.getItem(k)); } catch (e) { return null; } },
    set: function (k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) { /* private window */ } }
  };
  /* A child who was taught the British spelling is not wrong. */
  var ALSO = { color: ['colour'], jewelry: ['jewellery'], organize: ['organise'], realized: ['realised'],
    choreograph: [], neutral: [] };

  function clean(s) { return s.trim().toLowerCase().replace(/[‘’]/g, "'").replace(/\s+/g, ' '); }
  function same(typed, word) {
    var t = clean(typed), w = clean(word);
    return t === w || (Object.prototype.hasOwnProperty.call(ALSO, w) && ALSO[w].indexOf(t) >= 0);
  }
  function shuffle(a) {
    a = a.slice();
    for (var i = a.length - 1; i > 0; i--) {
      var j = Math.floor(Math.random() * (i + 1)), t = a[i];
      a[i] = a[j]; a[j] = t;
    }
    return a;
  }
  /* Hides the word, and endings added to it, inside its own sentence. */
  function blank(text, word) {
    if (!text) return '';
    var esc = word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return text.replace(new RegExp('(^|[^\\p{L}])' + esc + '(?=s\\b|[^\\p{L}]|$)', 'giu'), '$1____');
  }

  /* ---------- sound ---------- */
  var player = null, voices = [];
  function loadVoices() { voices = window.speechSynthesis ? speechSynthesis.getVoices() : []; }
  if (window.speechSynthesis) {
    loadVoices();
    speechSynthesis.addEventListener && speechSynthesis.addEventListener('voiceschanged', loadVoices);
  }
  function hush() {
    if (player) { player.pause(); player = null; }
    if (window.speechSynthesis) speechSynthesis.cancel();
  }
  function say(text, onFail) {
    if (!window.speechSynthesis || typeof SpeechSynthesisUtterance === 'undefined') { onFail && onFail(); return; }
    var u = new SpeechSynthesisUtterance(text);
    u.lang = 'en-US'; u.rate = 0.9;
    var v = voices.filter(function (x) { return /^en[-_]US/i.test(x.lang); })[0] ||
      voices.filter(function (x) { return /^en/i.test(x.lang); })[0];
    if (v) u.voice = v;
    u.onerror = function (e) {
      if (e.error !== 'canceled' && e.error !== 'interrupted' && onFail) onFail();
    };
    speechSynthesis.speak(u);
  }
  function hear(item, onFail) {
    hush();
    if (!item.a) { say(item.w, onFail); return; }
    var mine = new Audio(item.a);
    player = mine;
    var fellBack = false;
    var fallback = function () {
      if (fellBack || player !== mine) return;
      fellBack = true;
      say(item.w, onFail);
    };
    mine.addEventListener('error', fallback);
    var p = mine.play();
    if (p && p.catch) p.catch(function (e) { if (e.name !== 'AbortError' && e.name !== 'NotAllowedError') fallback(); });
  }

  /* ---------- the round ---------- */
  function Round(box, items, opt) {
    var self = this;
    this.box = box; this.items = items; this.opt = opt;
    this.i = 0; this.right = 0; this.missed = [];
    box.textContent = '';
    box.hidden = false;

    this.count = el('p', 'q-count');
    this.hearBtn = el('button', 'btn big', 'Hear the word');
    this.hearBtn.type = 'button';
    this.hearBtn.onclick = function () { self.speak(); self.input.focus(); };
    this.means = el('p', 'q-means');
    this.sent = el('p', 'q-sent');
    var form = el('form', 'q-form');
    this.label = el('label', 'sr', 'Type the word you hear');
    this.label.htmlFor = 'q-input';
    this.input = el('input', 'q-input');
    this.input.id = 'q-input';
    this.input.setAttribute('autocomplete', 'off');
    this.input.setAttribute('autocorrect', 'off');
    this.input.setAttribute('autocapitalize', 'none');
    this.input.setAttribute('spellcheck', 'false');
    this.input.setAttribute('placeholder', 'Type the word');
    this.input.maxLength = 60;
    this.go = el('button', 'btn', 'Check');
    this.go.type = 'submit';
    form.append(this.label, this.input, this.go);
    form.onsubmit = function (e) { e.preventDefault(); self.submit(); };
    this.out = el('div', 'q-out');
    this.out.setAttribute('role', 'status');
    box.append(this.count, this.hearBtn, this.means, this.sent, form, this.out);
    this.show();
  }
  Round.prototype.speak = function () {
    var self = this;
    hear(this.items[this.i], function () {
      self.out.className = 'q-out';
      self.out.textContent = 'This browser cannot read the word aloud. Use the meaning and the sentence.';
    });
  };
  Round.prototype.show = function () {
    var it = this.items[this.i];
    this.done = false;
    this.count.textContent = this.opt.bee
      ? 'Word ' + (this.i + 1) + '. One miss ends the bee.'
      : 'Word ' + (this.i + 1) + ' of ' + this.items.length;
    this.means.textContent = it.d ? blank(it.d, it.w) : '';
    this.means.hidden = !it.d;
    this.sent.textContent = it.e ? blank(it.e, it.w) : '';
    this.sent.hidden = !it.e;
    this.input.value = '';
    this.input.readOnly = false;
    this.go.textContent = 'Check';
    this.out.textContent = '';
    this.out.className = 'q-out';
    this.speak();
    this.input.focus({ preventScroll: true });
  };
  Round.prototype.submit = function () {
    if (this.done) { this.next(); return; }
    if (!this.input.value.trim()) { this.speak(); return; }
    var it = this.items[this.i], ok = same(this.input.value, it.w);
    this.done = true;
    this.input.readOnly = true;
    hush();
    this.out.textContent = '';
    if (ok) {
      this.right++;
      this.out.className = 'q-out good';
      this.out.append(el('strong', null, 'Correct. '), el('span', 'wordy', it.w));
    } else {
      this.missed.push(it);
      this.out.className = 'q-out bad';
      this.out.append(el('strong', null, 'It is spelled '), el('span', 'wordy', it.w),
        el('span', 'you', 'You typed ' + this.input.value.trim()));
    }
    if (it.f) this.out.append(el('span', 'fact', it.f));
    var last = this.i === this.items.length - 1 || (this.opt.bee && !ok);
    this.go.textContent = last ? 'See how you did' : 'Next word';
    this.go.focus({ preventScroll: true });
  };
  Round.prototype.next = function () {
    if (this.i === this.items.length - 1 || (this.opt.bee && this.missed.length)) { this.finish(); return; }
    this.i++;
    this.show();
  };
  Round.prototype.finish = function () {
    var self = this, box = this.box, opt = this.opt;
    hush();
    box.textContent = '';
    var won = this.right === this.items.length;
    var title = opt.bee
      ? (won ? 'You won the bee!' : this.right === 1 ? '1 word spelled' : this.right + ' words in a row')
      : this.right + ' of ' + this.items.length + ' correct';
    var h = el('h2', 'q-title', title);
    h.tabIndex = -1;
    box.append(h);
    if (opt.bestKey) {
      var best = store.get(opt.bestKey);
      best = typeof best === 'number' ? best : 0;
      if (this.right > best) {
        store.set(opt.bestKey, this.right);
        box.append(el('p', 'q-note', 'Your best so far on this device.'));
      } else if (best > 0) {
        box.append(el('p', 'q-note', 'Your best on this device: ' + best));
      }
    }
    if (this.missed.length) {
      box.append(el('p', 'q-note', 'Words to practice:'));
      var ul = el('ul', 'missed');
      this.missed.forEach(function (it) {
        var li = el('li');
        var b = el('button', 'say', 'Hear');
        b.type = 'button';
        b.setAttribute('aria-label', 'Hear ' + it.w);
        b.onclick = function () { hear(it); };
        li.append(b, el('span', 'wordy', it.w), el('span', 'mean', it.d || ''));
        ul.append(li);
      });
      box.append(ul);
    }
    var row = el('div', 'row');
    if (this.missed.length && !opt.bee) {
      var again = el('button', 'btn', 'Practice these words');
      again.type = 'button';
      again.onclick = function () { new Round(box, shuffle(self.missed), opt); };
      row.append(again);
    }
    var more = el('button', 'btn quiet', opt.again || 'New round');
    more.type = 'button';
    more.onclick = function () { opt.restart(); };
    if (opt.restart) row.append(more);
    box.append(row);
    h.focus({ preventScroll: true });
    box.scrollIntoView({ block: 'nearest' });
  };

  function beeWords(list) {
    var by = list.slice().sort(function (a, b) { return a.w.length - b.w.length || (a.w < b.w ? -1 : 1); });
    if (by.length <= 25) return by;
    var out = [];
    for (var t = 0; t < 5; t++) {
      var tier = by.slice(Math.floor(by.length * t / 5), Math.floor(by.length * (t + 1) / 5));
      out = out.concat(shuffle(tier).slice(0, 5));
    }
    return out;
  }

  /* ---------- page wiring ---------- */
  var dataTag = $('words');
  var data = dataTag ? JSON.parse(dataTag.textContent) : null;
  var audioBase = document.documentElement.getAttribute('data-audio') || '';
  function items(list) {
    return list.map(function (x) {
      return { w: x[0], d: x[1], e: x[2], f: x[3] || '', a: audioBase + encodeURIComponent(x[0].toLowerCase()) + '.mp3' };
    });
  }

  /* Word list pages and the home page: a ten-word round. */
  var box = $('practice'), start = $('start');
  if (box && start && data) {
    var pick = $('level');
    var run = function () {
      var key = pick ? pick.value : Object.keys(data)[0];
      var all = items(data[key]);
      start.parentNode.hidden = true;
      new Round(box, shuffle(all).slice(0, 10), {
        restart: function () { run(); }, again: 'Ten more words'
      });
    };
    start.onclick = run;
  }

  /* Mock bee. */
  var bee = $('bee-start');
  if (bee && data) {
    var runBee = function () {
      var lvl = $('level').value;
      $('setup').hidden = true;
      new Round($('practice'), beeWords(items(data[lvl])), {
        bee: true, bestKey: 'spellbee.mock.' + lvl, again: 'Another bee',
        restart: function () { runBee(); }
      });
    };
    bee.onclick = runBee;
  }

  /* Word lists: play buttons and the hide-the-words switch. */
  document.querySelectorAll('[data-say]').forEach(function (b) {
    b.addEventListener('click', function () {
      var w = b.getAttribute('data-say');
      hear({ w: w, a: audioBase + encodeURIComponent(w.toLowerCase()) + '.mp3' });
    });
  });
  var hide = $('hide');
  if (hide) hide.addEventListener('change', function () { document.body.classList.toggle('covered', hide.checked); });
  document.querySelectorAll('[data-print]').forEach(function (b) {
    b.addEventListener('click', function () { window.print(); });
  });

  /* Make your own test. */
  var own = $('own');
  if (own) {
    var MAX = 50;
    var parse = function (text) {
      var seen = {}, list = [], skipped = 0;
      text.split(/\r?\n/).forEach(function (line) {
        line.split(line.indexOf('=') >= 0 ? /\u0000/ : /,/).forEach(function (part) {
          var cut = part.indexOf('=');
          var w = (cut >= 0 ? part.slice(0, cut) : part).trim().replace(/\s+/g, ' ');
          var d = cut >= 0 ? part.slice(cut + 1).trim().slice(0, 140) : '';
          if (!w) return;
          if (w.length > 45 || !/^[\p{L}][\p{L}\p{M}'’ .-]*$/u.test(w) || seen[w.toLowerCase()] || list.length >= MAX) { skipped++; return; }
          seen[w.toLowerCase()] = 1;
          list.push({ w: w, d: d, e: '', a: '' });
        });
      });
      return { list: list, skipped: skipped };
    };
    var note = $('own-note');
    var read = function () {
      var r = parse(own.value);
      note.textContent = !r.list.length ? 'Type at least one word.'
        : r.list.length + (r.list.length === 1 ? ' word' : ' words') +
          (r.skipped ? '. ' + r.skipped + ' left out (repeats, numbers, too long, or past ' + MAX + ').' : '.');
      return r.list;
    };
    own.addEventListener('input', read);
    $('own-start').onclick = function () {
      var l = read();
      if (!l.length) { own.focus(); return; }
      var go = function () {
        new Round($('practice'), shuffle(l), { restart: go, again: 'Test again' });
        $('practice').scrollIntoView({ block: 'start' });
      };
      go();
    };
    $('own-share').onclick = function () {
      var l = read();
      if (!l.length) { own.focus(); return; }
      var url = location.href.split('#')[0] + '#list=' + encodeURIComponent(l.map(function (x) {
        return x.w + (x.d ? '=' + x.d : '');
      }).join('\n'));
      var out = $('own-link');
      out.hidden = false;
      out.value = url;
      out.focus(); out.select();
      var told = function (ok) { note.textContent = ok ? 'Link copied. Anyone who opens it gets this list.' : 'Copy the link below.'; };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(url).then(function () { told(true); }, function () { told(false); });
      } else { told(false); }
    };
    $('own-print').onclick = function () {
      var l = read();
      if (!l.length) { own.focus(); return; }
      var sheet = $('sheet');
      sheet.textContent = '';
      sheet.append(el('h2', null, 'Spelling test'), el('p', null, 'Name ____________________   Date ______________   Score ____ / ' + l.length));
      var ol = el('ol', 'lines');
      l.forEach(function (x) { ol.append(el('li', null, x.d || '')); });
      sheet.append(ol);
      var key = el('div', 'key');
      key.append(el('h2', null, 'Answers'));
      var kl = el('ol');
      l.forEach(function (x) { kl.append(el('li', null, x.w)); });
      key.append(kl);
      sheet.append(key);
      window.print();
    };
    var shared = /^#list=(.*)$/.exec(location.hash);
    if (shared) {
      try { own.value = decodeURIComponent(shared[1]).slice(0, 8000); } catch (e) { /* damaged link */ }
      if (own.value) { read(); }
    }
    window.addEventListener('hashchange', function () {
      var m = /^#list=(.*)$/.exec(location.hash);
      if (m) { try { own.value = decodeURIComponent(m[1]).slice(0, 8000); read(); } catch (e) { /* damaged link */ } }
    });
  }
})();
