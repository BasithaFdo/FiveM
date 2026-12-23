(function () {
    'use strict';

    var state = { config: null, busy: false, toastTimer: null, previewNoclip: false, previewVehicleGodmode: false };
    var hostMatch = window.location.hostname.match(/^cfx-nui-(.+)$/);
    var resource = hostMatch ? hostMatch[1] : (typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'lb_freeroam_admin_app');
    var browserPreview = !window.invokeNative && ['127.0.0.1', 'localhost'].indexOf(window.location.hostname) !== -1;

    function previewReply(name, body) {
        if (name === 'pakeAdmin:bootstrap') {
            return {
                ok: true,
                data: {
                    playerName: 'Browser Preview',
                    noclip: state.previewNoclip,
                    vehicleGodmode: state.previewVehicleGodmode,
                    vehicles: [
                        { label: 'Sultan RS', model: 'sultanrs' },
                        { label: 'Elegy', model: 'elegy' },
                        { label: 'Police Cruiser', model: 'police' },
                        { label: 'Baller', model: 'baller' }
                    ],
                    weapons: [
                        { label: 'ICED Skeleton AR', item: 'WEAPON_ARSKELGMSHOP' },
                        { label: 'ICED Pitviper', item: 'WEAPON_ICEDPITGMSHOP' }
                    ],
                    peds: ['mp_m_freemode_01', 'BlackPanther', 'Deadpool', 'DarthVader'],
                    restorePed: 'mp_m_freemode_01',
                    weather: ['EXTRASUNNY', 'CLEAR', 'CLOUDS', 'RAIN', 'THUNDER', 'FOGGY'],
                    launchers: [{ id: 'japan', label: 'Japan', description: 'Travel to Japan', resource: 'lb_japan_script' }],
                    resources: { lb_zombie_script: 'started', lb_japan_script: 'started' }
                }
            };
        }

        var action = body && body.action;
        if (action === 'noclip') {
            state.previewNoclip = !state.previewNoclip;
            return { ok: true, message: state.previewNoclip ? 'Noclip enabled.' : 'Noclip disabled.', data: { enabled: state.previewNoclip } };
        }
        if (action === 'vehicleGodmode') {
            state.previewVehicleGodmode = !state.previewVehicleGodmode;
            return { ok: true, message: state.previewVehicleGodmode ? 'Vehicle godmode enabled.' : 'Vehicle godmode disabled.', data: { enabled: state.previewVehicleGodmode } };
        }
        if (action === 'boostVehicle') {
            return { ok: true, message: 'Vehicle boosted with the txAdmin performance profile.' };
        }
        return { ok: true, message: 'Preview action completed.' };
    }

    function post(name, body) {
        if (browserPreview) return Promise.resolve(previewReply(name, body || {}));
        return fetch('https://' + resource + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {})
        }).then(function (response) { return response.json(); });
    }

    function escapeHtml(value) {
        return String(value == null ? '' : value).replace(/[&<>'"]/g, function (char) {
            return { '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;' }[char];
        });
    }

    function toast(message, ok) {
        if (!message) return;
        var element = document.getElementById('toast');
        clearTimeout(state.toastTimer);
        element.textContent = message;
        element.className = 'toast show ' + (ok ? 'success' : 'error');
        state.toastTimer = setTimeout(function () { element.className = 'toast'; }, 3000);
    }

    function setBusy(busy) {
        state.busy = busy;
        document.getElementById('content').classList.toggle('is-busy', busy);
    }

    function run(action, payload) {
        if (state.busy) return Promise.resolve(null);
        setBusy(true);
        return post('pakeAdmin:action', { action: action, payload: payload || {} })
            .then(function (reply) {
                reply = reply || { ok: false, message: 'No response.' };
                toast(reply.message, reply.ok === true);
                if (action === 'noclip' && reply.ok && reply.data) {
                    document.getElementById('noclipState').textContent = reply.data.enabled ? 'Currently on' : 'Currently off';
                }
                if (action === 'vehicleGodmode' && reply.ok && reply.data) {
                    setVehicleGodmodeState(reply.data.enabled === true);
                }
                return reply;
            })
            .catch(function () {
                toast('Could not reach the admin resource.', false);
                return null;
            })
            .finally(function () { setBusy(false); });
    }

    function setVehicleGodmodeState(enabled) {
        document.getElementById('vehicleGodmodeState').textContent = enabled ? 'Currently on' : 'Currently off';
        var button = document.getElementById('vehicleGodmodeButton');
        button.classList.toggle('is-active', enabled);
        button.setAttribute('aria-pressed', enabled ? 'true' : 'false');
    }

    function renderList(targetId, items, render) {
        document.getElementById(targetId).innerHTML = (items || []).map(render).join('');
    }

    function render(data) {
        state.config = data;
        document.getElementById('adminName').textContent = data.playerName || 'Administrator';
        document.getElementById('noclipState').textContent = data.noclip ? 'Currently on' : 'Currently off';
        setVehicleGodmodeState(data.vehicleGodmode === true);

        renderList('vehicleList', data.vehicles, function (item) {
            return '<button class="list-row" data-action="spawnVehicle" data-model="' + escapeHtml(item.model) + '"><span><strong>' + escapeHtml(item.label) + '</strong><small>Quick spawn</small></span><code>' + escapeHtml(item.model) + '</code></button>';
        });

        renderList('weaponList', data.weapons, function (item) {
            return '<button class="list-row" data-action="giveWeapon" data-item="' + escapeHtml(item.item) + '"><span><strong>' + escapeHtml(item.label) + '</strong><small>Tap to add weapon + ammo</small></span><code>' + escapeHtml(item.item) + '</code></button>';
        });

        renderPeds(data.peds || []);
        document.getElementById('restorePed').dataset.model = data.restorePed || 'mp_m_freemode_01';

        renderList('weatherList', data.weather, function (weather) {
            return '<button data-action="setWeather" data-weather="' + escapeHtml(weather) + '"><strong>' + escapeHtml(weather) + '</strong></button>';
        });

        renderList('launchers', data.launchers, function (launcher) {
            var running = !launcher.resource || data.resources[launcher.resource] === 'started';
            return '<button class="launcher" data-action="launch" data-id="' + escapeHtml(launcher.id) + '"><span><strong>' + escapeHtml(launcher.label) + '</strong><small>' + escapeHtml(launcher.description) + '</small></span><span class="state ' + (running ? 'on' : '') + '">' + (running ? 'READY' : 'OFFLINE') + '</span></button>';
        });

        document.querySelectorAll('[data-resource]').forEach(function (node) {
            var running = data.resources[node.dataset.resource] === 'started';
            node.textContent = running ? 'Resource online' : 'Resource offline';
        });
    }

    function renderPeds(items) {
        var query = document.getElementById('pedFilter').value.trim().toLowerCase();
        var filtered = items.filter(function (model) { return !query || model.toLowerCase().indexOf(query) !== -1; });
        renderList('pedList', filtered, function (model) {
            return '<button class="list-row" data-action="setPed" data-model="' + escapeHtml(model) + '"><span><strong>' + escapeHtml(model) + '</strong><small>Apply ped model</small></span><span>›</span></button>';
        });
    }

    const weatherSheet = document.getElementById('weather-sheet');
    document.getElementById('open-weather').onclick = () => weatherSheet.showModal();
    document.getElementById('close-weather').onclick = () => weatherSheet.close();

    document.addEventListener('click', function (event) {
        var tab = event.target.closest('[data-tab]');
        if (tab) {
            window.scrollTo(0, 0);
            document.querySelectorAll('.tab').forEach(function (item) { item.classList.toggle('active', item === tab); });
            document.querySelectorAll('.tab').forEach(function (item) { item.setAttribute('aria-current', item === tab ? 'page' : 'false'); });
            document.querySelectorAll('.panel').forEach(function (panel) { panel.classList.toggle('active', panel.dataset.panel === tab.dataset.tab); });
            return;
        }

        var button = event.target.closest('[data-action]');
        if (!button) return;
        var action = button.dataset.action;
        var payload = {};
        if (button.dataset.model) payload.model = button.dataset.model;
        if (button.dataset.item) payload.item = button.dataset.item;
        if (button.dataset.weather) payload.weather = button.dataset.weather;
        if (button.dataset.id) payload.id = button.dataset.id;
        if (action === 'setWeather') weatherSheet.close();
        run(action, payload);
    });

    document.getElementById('vehicleForm').addEventListener('submit', function (event) {
        event.preventDefault();
        run('spawnVehicle', { model: document.getElementById('vehicleModel').value.trim() });
    });

    document.getElementById('pedForm').addEventListener('submit', function (event) {
        event.preventDefault();
        run('setPed', { model: document.getElementById('pedModel').value.trim() });
    });

    document.getElementById('restorePed').addEventListener('click', function (event) {
        run('setPed', { model: event.currentTarget.dataset.model });
    });

    document.getElementById('timeForm').addEventListener('submit', function (event) {
        event.preventDefault();
        run('setTime', {
            hour: Number(document.getElementById('timeHour').value),
            minute: Number(document.getElementById('timeMinute').value)
        });
    });

    document.getElementById('pedFilter').addEventListener('input', function () {
        if (state.config) renderPeds(state.config.peds || []);
    });

    document.querySelectorAll('[data-filter]').forEach(field => {
        field.oninput = () => {
            const term = field.value.trim().toLowerCase();
            for (const row of document.getElementById(field.dataset.filter).children) {
                row.hidden = !row.textContent.toLowerCase().includes(term);
            }
        };
    });

    post('pakeAdmin:bootstrap', {})
        .then(function (reply) {
            if (!reply || !reply.ok) throw new Error(reply && reply.message || 'Permission denied.');
            render(reply.data);
            document.getElementById('loading').classList.add('hidden');
            if (browserPreview) {
                var previewTab = new URLSearchParams(window.location.search).get('tab');
                var previewTabButton = previewTab && document.querySelector('[data-tab="' + previewTab + '"]');
                if (previewTabButton) previewTabButton.click();
            }
        })
        .catch(function (error) {
            document.querySelector('#loading p').textContent = error.message || 'Could not open the admin app.';
            document.querySelector('#loading span').style.display = 'none';
        });
})();
