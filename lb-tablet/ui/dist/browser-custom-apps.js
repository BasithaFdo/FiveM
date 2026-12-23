const isLocalPreview =
    !window.invokeNative &&
    ["127.0.0.1", "localhost"].includes(window.location.hostname);

if (isLocalPreview) {
    const previewBase = `${window.location.origin}/custom-apps`;
    const customApps = [
        {
            identifier: "lb-carapp",
            resource: "lb_carapp",
            custom: true,
            name: "Showroom",
            description: "Browse, preview, add, edit, and spawn vehicles.",
            developer: "Motors Network",
            removable: false,
            ui: `${previewBase}/lb_carapp/html/index.html`,
            icon: `${previewBase}/lb_carapp/html/icon.svg`,
        },
        {
            identifier: "FreeRoamAdmin",
            resource: "lb_freeroam_admin_app",
            custom: true,
            name: "FreeRoam Admin",
            description: "FreeRoam server controls.",
            removable: false,
            ui: `${previewBase}/lb_freeroam_admin_app/ui/index.html`,
            icon: `${previewBase}/lb_freeroam_admin_app/ui/icon.svg`,
        },
        {
            identifier: "lb_freeroam_info_app",
            resource: "lb_freeroam_info_app",
            custom: true,
            name: "FreeRoam Info",
            description: "Browse server commands, keybinds, and saved shortcuts.",
            removable: false,
            ui: `${previewBase}/lb_freeroam_info_app/phone/index.html`,
            icon: `${previewBase}/lb_freeroam_info_app/phone/icon.svg`,
        },
        {
            identifier: "lb_freeroam_savecars_app",
            resource: "lb_freeroam_savecars_app",
            custom: true,
            name: "Save Cars",
            description: "Save, load, and manage your vehicle builds.",
            removable: false,
            ui: `${previewBase}/lb_freeroam_savecars_app/phone/index.html`,
            icon: `${previewBase}/lb_freeroam_savecars_app/phone/icon.svg`,
        },
        {
            identifier: "shop-247",
            resource: "lb_shop",
            custom: true,
            name: "24/7 Shop",
            description: "Order items, weapons, ammo, and essentials from 24/7.",
            developer: "24/7 Supermarkets",
            removable: false,
            ui: `${previewBase}/lb_shop/ui/index.html`,
            icon: `${previewBase}/lb_shop/ui/icon.svg`,
        },
    ];

    const addAppsToPreview = () => {
        for (const app of customApps) {
            window.postMessage(
                {
                    action: "addCustomApp",
                    data: { ...app },
                },
                window.location.origin,
            );
        }
    };

    window.setTimeout(addAppsToPreview, 500);
}
