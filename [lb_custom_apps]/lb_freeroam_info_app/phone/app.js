const app = "info";
const titles = { info: 'FreeRoam Info', carapp: 'Car Catalog', modcars: 'Saved Builds', shop: 'Shop' };
const find = selector => document.querySelector(selector);
const search = find('#search');
const category = find('#category');
const list = find('#list');
const status = find('#status');
let rows = [];
let busy = false;
let favouritesOnly = false;
let favourites = new Set();
try { favourites = new Set(JSON.parse(localStorage.getItem('freeroam_info_favourites') || '[]')); } catch (_) { favourites = new Set(); }
function entryKey(row) { return String(row.name || row.label || '') + '|' + String(row.category || ''); }

function render() {
    const query = search.value.trim().toLowerCase();
    const matches = rows.filter(row => (!favouritesOnly || favourites.has(entryKey(row))) && (!category.value || row.category === category.value) && [row.name, row.description, row.category]
        .some(value => String(value ?? '').toLowerCase().includes(query)));
    showCount(matches.length);
    const links = find('#category-links');
    links.replaceChildren(...Array.from(category.options, option => {
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = option.textContent;
        button.setAttribute('aria-pressed', String(option.selected));
        button.onclick = () => {
            category.value = option.value;
            category.dispatchEvent(new Event('change', { bubbles: true }));
            [...links.children].find(item => item.getAttribute('aria-pressed') === 'true')?.focus();
        };
        return button;
    }));
    const groups = new Map();
    for (const row of matches) {
        const key = row.category || 'Other';
        if (!groups.has(key)) groups.set(key, []);
        groups.get(key).push(row);
    }
    list.replaceChildren(...Array.from(groups, ([key, entries]) => {
        const group = document.createElement('section');
        const heading = document.createElement('h3');
        const count = document.createElement('span');
        const cards = document.createElement('div');
        heading.textContent = key;
        count.textContent = entries.length;
        heading.append(count);
        cards.className = 'command-grid';
        cards.append(...entries.map(commandCard));
        group.append(heading, cards);
        return group;
    }));
}

function commandCard(row) {
        const card = document.createElement('article');
        const text = document.createElement('div');
        const title = document.createElement('strong');
        const detail = document.createElement('small');
        const icon = document.createElement('span');
        icon.className = 'command-icon';
        if (typeof row.icon === 'string' && row.icon.trim()) {
            icon.textContent = row.icon;
        } else {
            icon.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 15h-2v-6h2v6zm0-8h-2V7h2v2z"/></svg>';
        }
        if (typeof row.image === 'string' && /^https:\/\//i.test(row.image)) {
            const image = document.createElement('img');
            image.className = 'command-image';
            image.alt = '';
            image.loading = 'lazy';
            image.onerror = () => image.remove();
            image.src = row.image;
            card.append(image);
        }
        title.textContent = row.label || row.name || row.model;
        detail.textContent = row.description || '';
        if (title.textContent.length > 15 || detail.textContent.length > 60) card.classList.add('long-entry');
        text.append(title, detail);
        card.append(icon, text);
        const favourite = document.createElement('button');
        favourite.type = 'button';
        favourite.className = 'favourite-button';
        const saved = favourites.has(entryKey(row));
        favourite.setAttribute('aria-pressed', String(saved));
        favourite.setAttribute('aria-label', (saved ? 'Remove favourite ' : 'Save favourite ') + (row.name || row.label || 'command'));
        favourite.title = saved ? 'Remove favourite' : 'Save favourite';
        favourite.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2-5.6-2.9-5.6 2.9 1.1-6.2L3 9.6l6.2-.9L12 3Z"/></svg>';
        favourite.addEventListener('click', () => {
            if (favourites.has(entryKey(row))) favourites.delete(entryKey(row)); else favourites.add(entryKey(row));
            try { localStorage.setItem('freeroam_info_favourites', JSON.stringify([...favourites])); } catch (_) {}
            render();
        });
        card.append(favourite);

        return card;
}

async function request(action, data = {}) {
    if (busy) return;
    busy = true;
    status.textContent = 'Loading…';
    render();
    let refresh = false;
    try {
        const response = await fetch('https://lb_freeroam_info_app/playerApp', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ app, action, ...data })
        });
        const reply = await response.json();
        if (!response.ok || !reply.ok) throw Error(reply.message || 'App unavailable.');
        if (action === 'list') {
            rows = Array.isArray(reply.data) ? reply.data : [];
            const selected = category.value;
            const categories = [...new Set(rows.map(row => row.category).filter(Boolean))];
            category.replaceChildren(new Option('All categories', ''), ...categories.map(name => new Option(name, name)));
            if (categories.includes(selected)) category.value = selected;
        }
        refresh = action === 'save';
        status.textContent = reply.message || (action === 'list' ? '' : 'Done.');
    } catch (error) {
        status.textContent = error.message || 'App unavailable.';
    } finally {
        busy = false;
        render();
        if (refresh) request('list');
    }
}

find('h1').textContent = titles[app] || 'FreeRoam';
find('#refresh').addEventListener('click', () => request('list'));
category.addEventListener('change', () => {
    if (status.textContent === 'No matching entries.') status.textContent = '';
    render();
});
search.addEventListener('input', () => {
    if (status.textContent === 'No matching entries.') status.textContent = '';
    render();
});
if (titles[app]) request('list');

function showCount(count) {
    document.getElementById('count').value = count;
    document.getElementById('empty').hidden = count !== 0 || busy || !!status.textContent;
    document.getElementById('empty').firstChild.textContent = favouritesOnly ? 'No saved favourites found.' : 'No matches found.';
}
document.getElementById('reset').onclick = () => {
    document.getElementById('search').value = '';
    document.querySelectorAll('#category,#sort').forEach(field => field.value = '');
    favouritesOnly = false;
    document.querySelector('#favourites-tab')?.setAttribute('aria-pressed', 'false');
    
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
        toggle.className = 'mobile-category-toggle';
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
    const favouriteTab = document.createElement('button');
    favouriteTab.type = 'button'; favouriteTab.id = 'favourites-tab'; favouriteTab.textContent = 'Saved';
    favouriteTab.setAttribute('aria-pressed', 'false');
    favouriteTab.addEventListener('click', () => {
        favouritesOnly = !favouritesOnly;
        favouriteTab.setAttribute('aria-pressed', String(favouritesOnly));
        render();
    });
    nav.append(favouriteTab);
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
