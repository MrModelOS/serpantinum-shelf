.pragma library

const images = ["image/png", "image/jpeg", "image/webp", "image/gif"];

function imageType(event) {
    return images.find(type => event.formats.indexOf(type) !== -1);
}

function accepts(event) {
    return (event.supportedActions & Qt.CopyAction) !== 0
        && (event.hasUrls || event.hasText || !!imageType(event));
}

function decoded(part) {
    try { return decodeURIComponent(part); }
    catch (error) { return part; } // A file name need not be valid UTF-8.
}

function uri(value) {
    if (/^file:\/\/(?:localhost)?\//i.test(value)) {
        const path = value.replace(/^file:\/\/(?:localhost)?/i, "").replace(/\/$/, "");
        const slash = path.lastIndexOf("/");
        const name = decoded(path.slice(slash + 1)).replace(/[\r\n\u2028\u2029]+/g, " ") || "/";
        const ext = name.match(/\.([a-z0-9]{1,6})$/i);
        return {
            kind: "file", value, title: name, detail: decoded(path.slice(0, slash)) || "/",
            ext: ext ? ext[1].toUpperCase() : "",
            preview: /\.(png|jpe?g|gif|webp|bmp|avif)$/i.test(name) ? value : ""
        };
    }
    const link = value.match(/^https?:\/\/([^/?#\s]+)(.*)$/i);
    if (link) return {kind: "link", value, title: link[1], detail: link[2]};
    return {kind: "text", value, title: value};
}

function readDrop(event) {
    // An offer can change actions after enter. Never claim a move-only drop.
    if (!(event.supportedActions & Qt.CopyAction)) return [];
    if (event.hasUrls) {
        // A failed XDG file transfer can expose the portal key as a relative URL.
        // Never put that key (or a file manager's fallback label) on the shelf.
        const urls = Array.from(event.urls, url => String(url));
        return urls.every(url => /^[a-z][a-z0-9+.-]*:/i.test(url)) ? urls.map(uri) : [];
    }
    const mime = imageType(event);
    if (mime) {
        const value = event.getDataAsArrayBuffer(mime);
        if (value.byteLength) {
            // Avoid keeping a second, base64-encoded copy of large images for a thumbnail.
            const preview = value.byteLength <= 1024 * 1024 ? "data:" + mime + ";base64," + Qt.btoa(value) : "";
            return [{kind: "image", value, mime, preview, detail: mime.split("/")[1].toUpperCase()}];
        }
    }
    const value = event.hasText ? event.text : "";
    if (!value.trim()) return [];
    if (/^https?:\/\/\S+$/i.test(value)) return [uri(value)];
    return [{kind: "text", value, title: value.replace(/\s+/g, " ").trim()}];
}

function merge(existing, incoming, duplicates) {
    // A literal "file:///..." snippet must not hide a later real file drop.
    const seen = {file: new Map(), link: new Map(), text: new Map()};
    for (const item of existing) {
        if (item.kind !== "image") seen[item.kind].set(item.value, item);
    }
    let entries = existing;
    for (const item of incoming) {
        if (item.kind !== "image") {
            const values = seen[item.kind];
            const match = values.get(item.value);
            // Mark this key handled: one toss OR one knock per row per drop.
            if (match === null) continue;
            values.set(item.value, null);
            if (match) {
                if (duplicates) duplicates.push(match.id);
                continue;
            }
        }
        if (entries === existing) entries = existing.slice();
        entries.push(item);
    }
    return entries;
}

function emptyStack(id) {
    return {id, entries: [], selectedIds: new Set(), undo: null};
}

function createDeck() {
    return {stacks: [emptyStack(1)], index: 0, nextId: 2};
}

function addStack(deck) {
    return {
        stacks: deck.stacks.concat(emptyStack(deck.nextId)),
        index: deck.stacks.length,
        nextId: deck.nextId + 1
    };
}

function closeStack(deck, packingId) {
    const current = deck.stacks[deck.index];
    if (deck.stacks.length === 1 || current.entries.length || current.id === packingId) return deck;
    const stacks = deck.stacks.slice();
    stacks.splice(deck.index, 1);
    return {stacks, index: Math.min(deck.index, stacks.length - 1), nextId: deck.nextId};
}

// Replace only the changed stack. Entries (including raw image buffers) stay by reference.
function updateStack(deck, index, changes, nextId = deck.nextId) {
    const stacks = deck.stacks.slice();
    stacks[index] = Object.assign({}, stacks[index], changes);
    return {stacks, index: deck.index, nextId};
}

function append(deck, incoming, archiveId, ids = [], duplicates = []) {
    const archive = archiveId !== undefined;
    const index = archive ? deck.stacks.findIndex(stack => stack.id === archiveId) : deck.index;
    if (index < 0 || (archive && incoming[0].kind !== "file")) return deck;
    const stack = deck.stacks[index];
    const entries = merge(stack.entries, incoming, duplicates);
    if (!archive && entries === stack.entries) return deck;

    // IDs survive delegate recycling and Qt copying ArrayBuffers across delegate boundaries.
    let nextId = deck.nextId;
    for (let i = stack.entries.length; i < entries.length; ++i) {
        entries[i].id = nextId++;
        ids.push(entries[i].id);
    }
    const selectedIds = new Set();
    if (archive) {
        const zipId = ids.length ? ids[0] : duplicates[0];
        if (entries.some(item => item.kind === "file" && item.id !== zipId)) selectedIds.add(zipId);
    }
    return updateStack(deck, index, {entries, selectedIds, undo: null}, nextId);
}

function discard(deck, ids, screen, now) {
    const stack = deck.stacks[deck.index];
    const entries = [], removedIds = [];
    for (const item of stack.entries) {
        if (!ids || ids.has(item.id)) removedIds.push(item.id);
        else entries.push(item);
    }
    if (!removedIds.length) return deck;
    const selectedIds = new Set();
    if (stack.selectedIds.size) {
        let files = 0;
        for (const item of entries) {
            if (item.kind !== "file") continue;
            ++files;
            if (stack.selectedIds.has(item.id)) selectedIds.add(item.id);
        }
        if (files < 2) selectedIds.clear();
    }
    const undo = {entries: stack.entries, selectedIds: stack.selectedIds, removedIds, screen, until: now + 5000};
    return updateStack(deck, deck.index, {entries, selectedIds, undo});
}

function restore(deck, now) {
    const undo = deck.stacks[deck.index].undo;
    if (!undo) return deck;
    if (now >= undo.until) return updateStack(deck, deck.index, {undo: null});
    return updateStack(deck, deck.index, {entries: undo.entries, selectedIds: undo.selectedIds, undo: null});
}

function expire(deck, now) {
    let stacks = deck.stacks;
    for (let i = 0; i < stacks.length; ++i) {
        const stack = stacks[i];
        if (!stack.undo || stack.undo.until > now) continue;
        if (stacks === deck.stacks) stacks = stacks.slice();
        stacks[i] = Object.assign({}, stack, {undo: null});
    }
    return stacks === deck.stacks ? deck : Object.assign({}, deck, {stacks});
}

function mimeData(items) {
    const first = items[0];
    if (first.kind === "image") return {[first.mime]: first.value};
    if (first.kind === "text") return {"text/plain": first.value};
    if (first.kind === "link") return {"text/uri-list": first.value, "text/plain": first.value};
    // QQuickDrag splits a URI list on CRLF, not LF. Preserve the original URL escaping.
    return {"text/uri-list": items.map(file => file.value).join("\r\n")};
}
