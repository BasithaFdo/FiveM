const app = "savecars";
const titles = { info: 'FreeRoam Info', carapp: 'Car Catalog', savecars: 'Save Cars', shop: 'Shop' };
const find = selector => document.querySelector(selector);
const search = find('#search');
const list = find('#list');
const status = find('#status');
let rows = [];
let busy = false;
let pendingDelete = null;
let previousFocus = null;
const dialog = find('#delete-dialog');

function render() {
    const query = search.value.trim().toLowerCase();
    const matches = rows.filter(row => [row.name, row.description, row.category, row.label, row.model, row.brand]
        .some(value => String(value ?? '').toLowerCase().includes(query)));
    showCount(matches.length);
    list.replaceChildren(...matches.map(row => {
        const card = document.createElement('article');
        const text = document.createElement('div');
        const title = document.createElement('strong');
        const detail = document.createElement('small');
        title.textContent = row.label || row.name || row.model;
        detail.textContent = [row.brand, row.model, row.category].filter(Boolean).join(' · ');
        text.append(title, detail);
        card.append(text);
        const button = document.createElement('button');
        button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 17H4v-5l2.1-5.2A2 2 0 0 1 8 5.5h8a2 2 0 0 1 1.9 1.3L20 12v5h-1m-14 0h14M6 17v2m12-2v2M4 12h16M7.5 14.5h1m7 0h1"/></svg>';
        button.setAttribute('aria-label', 'Load ' + (row.name || 'saved build'));
        button.title = 'Load';
        button.disabled = busy;
        button.addEventListener('click', () => request('spawn', { id: row.id, model: row.model }));
        const actions = document.createElement('div');
        actions.className = 'build-actions';
        const remove = document.createElement('button');
        remove.type = 'button';
        remove.className = 'delete-build';
        remove.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M10 4h4M7 7l1 13h8l1-13M10 11v5m4-5v5"/></svg>';
        remove.title = 'Delete';
        remove.disabled = busy;
        remove.setAttribute('aria-label', 'Delete ' + (row.name || 'saved build'));
        remove.addEventListener('click', () => {
            pendingDelete = row;
            previousFocus = remove;
            find('#delete-description').textContent = 'Delete “' + (row.name || 'this build') + '”? This cannot be undone.';
            dialog.showModal();
            find('#cancel-delete').focus();
        });
        actions.append(button, remove);
        card.append(actions);
        return card;
    }));
}

async function request(action, data = {}) {
    if (busy) return;
    busy = true;
    status.textContent = 'Loading…';
    render();
    let refresh = false;
    try {
        const response = await fetch('https://lb_freeroam_savecars_app/playerApp', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ app, action, ...data })
        });
        const reply = await response.json();
        if (!response.ok || !reply.ok) throw Error(reply.message || 'App unavailable.');
        if (action === 'list') rows = Array.isArray(reply.data) ? reply.data : [];
        refresh = action === 'save' || action === 'delete';
        if (action === 'save') { find('#save').reset(); find('#save-dialog').close(); }
        status.textContent = reply.message || (action === 'list' ? '' : 'Done.');
    } catch (error) {
        status.textContent = error.message || 'App unavailable.';
    } finally {
        busy = false;
        render();
        if (refresh) {
            const message = status.textContent;
            await request('list');
            if (!status.textContent) status.textContent = message;
        }
    }
}

find('h1').textContent = titles[app] || 'FreeRoam';
find('#refresh').addEventListener('click', () => request('list'));
search.addEventListener('input', () => {
    if (status.textContent === 'No matching entries.') status.textContent = '';
    render();
});
find('#save').hidden = find('#store').hidden = app !== 'savecars';
find('#save').addEventListener('submit', event => {
    event.preventDefault();
    const name = find('#build-name').value.trim();
    if (name && !busy) { find('#save-dialog').close(); request('save', { name }); }
});
find('#store').addEventListener('click', () => request('store'));
find('#cancel-delete').addEventListener('click', () => dialog.close());
find('#confirm-delete').addEventListener('click', () => {
    const row = pendingDelete;
    dialog.close();
    if (row) request('delete', { id: row.id });
});
dialog.addEventListener('close', () => { pendingDelete = null; if (previousFocus && previousFocus.isConnected) previousFocus.focus(); });
if (titles[app]) request('list');

function showCount(count) {
    document.getElementById('count').value = count;
    document.getElementById('empty').hidden = count !== 0 || busy || !!status.textContent;
}
document.getElementById('reset').onclick = () => {
    document.getElementById('search').value = '';
    document.querySelectorAll('#category,#sort').forEach(field => field.value = '');
    
    render();
};

// Keep progress and errors visible, then clear successful confirmations.
(() => {
    const message = document.getElementById('status');
    let timer;
    new MutationObserver(() => {
        clearTimeout(timer);
        const current = message.textContent.trim();
        if (/^(done\.?|order confirmed\.?|spawn requested\.?)$/i.test(current)) {
            timer = setTimeout(() => { if (message.textContent.trim() === current) message.textContent = ''; }, 3500);
        }
    }).observe(message, { childList: true, characterData: true, subtree: true });
})();

// Local section navigation and accessible selection sheet.
(() => {
    const main = document.querySelector('main');
    const tools = document.querySelector('.tools');
    const results = document.querySelector('.results');
    if (!main || !tools || !results) return;
    const nav = document.createElement('nav');
    nav.className = 'section-nav';
    nav.setAttribute('aria-label', 'App sections');
    const categoryField = document.querySelector('#category');
    const heading = document.querySelector('.results h2');
    if (categoryField) {
        const filters = categoryField.closest('.pair') || document.createElement('div');
        if (!filters.parentNode) {
            tools.append(filters);
            filters.append(categoryField);
        }
        filters.hidden = true;
        const toggle = document.createElement('button');
        toggle.type = 'button';
        toggle.textContent = 'Filters';
        toggle.setAttribute('aria-expanded','false');
        toggle.onclick = () => {
            filters.hidden = !filters.hidden;
            toggle.setAttribute('aria-expanded', String(!filters.hidden));
            if (!filters.hidden) tools.scrollIntoView({block:'nearest'});
        };
        nav.append(toggle);
        const sync = () => {
            const fields = [...filters.querySelectorAll('select')];
            const total = fields.filter(field => field.value).length;
            toggle.textContent = total ? 'Filters · ' + total : 'Filters';
            fields.forEach(field => field.nextElementSibling?.dispatchEvent(new Event('sync')));
        };
        filters.addEventListener('change',sync);
        document.querySelector('#reset').addEventListener('click',sync);
        document.querySelector('#basket')?.addEventListener('click',sync);
        new MutationObserver(sync).observe(categoryField,{childList:true});
    }
    heading.append(nav);
    document.querySelectorAll('select').forEach(select => {
        const trigger = document.createElement('button');
        trigger.addEventListener('sync', () => update());
        trigger.type = 'button'; trigger.className = 'select-trigger';
        trigger.setAttribute('aria-haspopup', 'dialog');
        const label = select.getAttribute('aria-label') || 'Choose an option';
        const update = () => { trigger.textContent = (select.selectedOptions[0]?.textContent || label); trigger.setAttribute('aria-label', label + ', ' + (select.selectedOptions[0]?.textContent || '')); trigger.disabled = select.disabled; };
        select.insertAdjacentElement('afterend', trigger);
        select.classList.add('native-select-hidden');
        select.tabIndex = -1;
        select.setAttribute('aria-hidden', 'true');
        select.addEventListener('change', update);
        new MutationObserver(update).observe(select, {childList:true, subtree:true, attributes:true, attributeFilter:['disabled']});
        update();
        trigger.addEventListener('click', () => {
            const sheet = document.createElement('dialog');
            sheet.className = 'select-sheet';
            sheet.setAttribute('aria-label', label);
            const title = document.createElement('h2'); title.textContent = label;
            const list = document.createElement('div'); list.className = 'select-options';
            for (const option of select.options) {
                const item = document.createElement('button');
                item.type = 'button'; item.textContent = option.textContent;
                item.disabled = option.disabled;
                item.setAttribute('aria-pressed', String(option.selected));
                item.addEventListener('click', () => { select.value = option.value; select.dispatchEvent(new Event('change', {bubbles:true})); sheet.close(); });
                list.append(item);
            }
            const cancel = document.createElement('button'); cancel.type = 'button'; cancel.className = 'select-cancel'; cancel.textContent = 'Cancel'; cancel.addEventListener('click', () => sheet.close());
            sheet.append(title, list, cancel); document.body.append(sheet);
            sheet.addEventListener('close', () => { sheet.remove(); trigger.focus(); });
            sheet.showModal(); (list.querySelector('[aria-pressed="true"]') || cancel).focus();
        });
    });
})();

find('#open-save').onclick = () => { find('#save-dialog').showModal(); find('#build-name').focus(); };
find('#close-save').onclick = () => find('#save-dialog').close();
