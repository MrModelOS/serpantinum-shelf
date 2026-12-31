const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const api = {Qt: {CopyAction: 1}};
vm.runInNewContext(fs.readFileSync(require.resolve('../ShelfData.js'), 'utf8').replace('.pragma library', ''), api);

const a = 'file:///home/first/%D0%9C%D0%B0%D0%B9%20%231%25.png';
const b = a.replace('first', 'second');
const files = urls => api.readDrop({supportedActions: 1, hasUrls: true, urls, hasText: true, text: 'fallback'});
const text = value => api.readDrop({supportedActions: 1, formats: ['text/plain'], hasText: true, text: value});
const stack = api.merge(files([a]), files([a, b, b]));
assert.equal(stack[0].title, 'Май #1%.png');
assert.equal(stack[1].detail, '/home/second');
assert.equal(api.mimeData(stack)['text/uri-list'], a + '\r\n' + b);
assert.equal(api.mimeData(files(['file:///tmp/%FF.jpg']))['text/uri-list'], 'file:///tmp/%FF.jpg');
const splitName = 'file:///tmp/first%0D%0Asecond.png';
const singleLine = files([splitName]);
assert.equal(singleLine[0].title, 'first second.png');
assert.equal(api.mimeData(singleLine)['text/uri-list'], splitName);
assert.equal(api.accepts({supportedActions: 2, hasUrls: true}), false);
const offer = {supportedActions: 3, hasUrls: true, urls: [a]};
assert.equal(api.accepts(offer), true);
offer.supportedActions = 2;
assert.equal(api.readDrop(offer).length, 0);
assert.equal(files([]).length, 0);
assert.equal(files(['unresolved-portal-key']).length, 0);
const snippet = '  <i>текст</i>\n\tvalue\n';
assert.equal(api.mimeData(text(snippet))['text/plain'], snippet);
assert.equal(api.mimeData(text(a))['text/uri-list'], undefined);
assert.equal(api.merge(text(a), files([a]))[1].kind, 'file');
const link = 'https://example.org/a%20b?q=1#test';
assert.equal(api.mimeData(text(link))['text/uri-list'], link);
assert.equal(api.mimeData(files([link]))['text/plain'], link);
assert.equal(files(['https://example.org/image.png'])[0].preview, undefined);

const current = deck => deck.stacks[deck.index];
function drop(deck, incoming, archiveId) {
    const ids = [], duplicates = [];
    return {deck: api.append(deck, incoming, archiveId, ids, duplicates), ids, duplicates};
}

// Repeats within one offer produce one arrival, never a knock on a just-created row.
const initial = drop(api.createDeck(), files([a, a, link]));
const [file, web] = current(initial.deck).entries;
assert.deepEqual(initial.ids, [file.id, web.id]);
assert.deepEqual(initial.duplicates, []);
const typed = drop(initial.deck, text(a));
const literal = current(typed.deck).entries[2];
assert.deepEqual(typed.ids, [literal.id]);
assert.deepEqual(drop(typed.deck, text(a)).duplicates, [literal.id]);
const opaque = 'file:///tmp/%FF.jpg';
const mixed = drop(typed.deck, files([link, b, a, opaque, b, a]));
const [, , , second, undecodable] = current(mixed.deck).entries;
assert.deepEqual(mixed.ids, [second.id, undecodable.id]);
assert.deepEqual(mixed.duplicates, [web.id, file.id]);
assert.equal(api.mimeData([second, undecodable])['text/uri-list'], b + '\r\n' + opaque);
const repeated = drop(mixed.deck, files([opaque, opaque]));
assert.equal(repeated.deck, mixed.deck);
assert.deepEqual(repeated.ids, []);
assert.deepEqual(repeated.duplicates, [undecodable.id]);

// A duplicate is local to its stack and must not consume the previous removal.
let deck = api.append(api.createDeck(), files([a, b]));
const first = current(deck);
const [aId, bId] = first.entries.map(item => item.id);
deck = api.updateStack(deck, deck.index, {selectedIds: new Set([aId, bId])});
deck = api.discard(deck, new Set([bId + 100, aId]), 'left', 100);
assert.deepEqual([...current(deck).undo.removedIds], [aId]);
assert.equal(current(deck).selectedIds.size, 0);
assert.equal(api.append(deck, files([b])), deck);
deck = api.addStack(deck);
assert.equal(current(deck).entries.length, 0);
assert.equal(current(deck).undo, null);
deck = api.append(deck, files([b]));
assert.notEqual(current(deck).entries[0].id, bId);
assert.equal(api.closeStack(deck, null), deck);
const otherId = current(deck).entries[0].id;
assert.deepEqual(drop(deck, files([b])).duplicates, [otherId]);
deck = api.discard(deck, null, 'right', 1200);
assert.equal(api.closeStack(deck, current(deck).id), deck);
const expired = api.expire(deck, 5100);
assert.equal(expired.stacks[0].undo, null);
assert.equal(current(expired).undo.screen, 'right');
assert.deepEqual([...current(expired).undo.removedIds], [otherId]);
assert.equal(current(api.restore(expired, 6199)).entries[0].value, b);
assert.equal(current(api.restore(expired, 6200)).entries.length, 0);

const removedId = current(deck).id;
deck = api.closeStack(deck, null);
assert.equal(current(deck).id, first.id);
assert.equal(current(deck).undo.screen, 'left');
deck = api.restore(deck, 3000);
assert.equal(current(deck).entries, first.entries);
assert.deepEqual([...current(deck).selectedIds], [aId, bId]);

// Packing finishes in the background without replacing originals or switching stacks.
const zip = 'file:///tmp/Shelf%20files.zip';
deck = api.addStack(deck);
assert.notEqual(current(deck).id, removedId);
const background = current(deck);
deck = api.append(deck, files([zip]), first.id);
assert.equal(current(deck), background);
assert.equal(api.append(deck, files([zip]), removedId), deck);
deck = api.closeStack(deck, null);
assert.equal(current(deck).entries[0], first.entries[0]);
assert.equal(current(deck).entries[1], first.entries[1]);
const packed = current(deck).entries[2];
assert.equal(api.mimeData([packed])['text/uri-list'], zip);
assert.deepEqual([...current(deck).selectedIds], [packed.id]);
const repacked = drop(deck, files([zip]), first.id);
assert.deepEqual(repacked.ids, []);
assert.deepEqual(repacked.duplicates, [packed.id]);
assert.deepEqual([...current(repacked.deck).selectedIds], [packed.id]);
deck = api.discard(deck, new Set([aId]), 'left', 4000);
assert.deepEqual([...current(deck).selectedIds], [packed.id]);
deck = api.append(deck, files([a]));
assert.equal(current(deck).undo, null);
assert.equal(current(deck).selectedIds.size, 0);

// Raw images remain typed and are not copied when moving in and out of undo.
const pixels = new ArrayBuffer(1024 * 1024 + 1);
const image = api.readDrop({supportedActions: 1, formats: ['image/webp'], getDataAsArrayBuffer: () => pixels});
deck = api.append(api.createDeck(), image);
const otherPixels = new ArrayBuffer(pixels.byteLength);
const otherImage = api.readDrop({supportedActions: 1, formats: ['image/webp'], getDataAsArrayBuffer: () => otherPixels});
const images = drop(deck, otherImage);
const [original, another] = current(images.deck).entries;
assert.notEqual(original.id, another.id);
assert.deepEqual(images.ids, [another.id]);
assert.deepEqual(images.duplicates, []);
assert.equal(api.mimeData([another])['image/webp'], otherPixels);
deck = api.discard(images.deck, null, 'right', 0);
assert.deepEqual([...current(deck).undo.removedIds], [original.id, another.id]);
assert.equal(api.closeStack(deck, null), deck);
assert.equal(api.mimeData(current(api.restore(deck, 1)).entries)['image/webp'], pixels);
