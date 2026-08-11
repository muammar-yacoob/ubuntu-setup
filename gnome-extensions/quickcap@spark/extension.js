import GObject from 'gi://GObject';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';
import Meta from 'gi://Meta';
import St from 'gi://St';
import Clutter from 'gi://Clutter';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as ModalDialog from 'resource:///org/gnome/shell/ui/modalDialog.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

// Frog's own --extract_to_clipboard leaves the raw PNG on the clipboard on
// GNOME 50/Wayland. Drive the native screenshot UI instead and let ocrclip
// recognise whatever lands on the clipboard.
const OCRCLIP = [GLib.get_home_dir() + '/.local/bin/ocrclip'];
const KOOHA = ['flatpak', 'run', 'io.github.seadve.Kooha'];

const ACTIONS = [
    {id: 'shot', key: 's', icon: 'camera-photo-symbolic', label: 'Screenshot', sub: 'Region · window · record'},
    {id: 'ocr', key: 'o', icon: 'edit-copy-symbolic', label: 'OCR Text', sub: 'Region → clipboard'},
    {id: 'gif', key: 'g', icon: 'camera-video-symbolic', label: 'Record GIF', sub: 'Kooha'},
];

function spawn(argv) {
    try {
        // Subprocess reaps itself; spawn_async with DO_NOT_REAP_CHILD leaked zombies.
        Gio.Subprocess.new(argv, Gio.SubprocessFlags.NONE);
    } catch (e) {
        logError(e, 'QuickCap: failed to spawn ' + argv.join(' '));
    }
}

const CaptureMenu = GObject.registerClass(
class CaptureMenu extends ModalDialog.ModalDialog {
    _init(onPick) {
        super._init({destroyOnClose: true});
        this._onPick = onPick;

        const row = new St.BoxLayout({
            orientation: Clutter.Orientation.HORIZONTAL,
            style: 'spacing: 10px; padding: 8px;',
        });
        this.contentLayout.add_child(row);

        for (const a of ACTIONS) {
            const btn = new St.Button({
                can_focus: true,
                style_class: 'button',
                style: 'padding: 20px 24px; border-radius: 12px;',
            });
            const col = new St.BoxLayout({
                orientation: Clutter.Orientation.VERTICAL,
                style: 'spacing: 8px;',
            });
            col.add_child(new St.Icon({
                icon_name: a.icon,
                icon_size: 42,
                x_align: Clutter.ActorAlign.CENTER,
            }));
            col.add_child(new St.Label({
                text: a.label,
                style: 'font-weight: bold;',
                x_align: Clutter.ActorAlign.CENTER,
            }));
            col.add_child(new St.Label({
                text: `${a.sub}   (${a.key.toUpperCase()})`,
                style: 'font-size: 0.8em; opacity: 0.6;',
                x_align: Clutter.ActorAlign.CENTER,
            }));
            btn.set_child(col);
            btn.connect('clicked', () => this._pick(a.id));
            row.add_child(btn);
        }

        this._openedAt = GLib.get_monotonic_time();

        this.connect('key-press-event', (_o, event) => {
            if (event.get_key_symbol() === Clutter.KEY_Escape) {
                this.close(global.get_current_time());
                return Clutter.EVENT_STOP;
            }
            // The Super+S accelerator's own "s" lands in the dialog the instant
            // it opens and would fire Screenshot before the user picks anything.
            // Ignore keys for a moment, and any key still held with Super down.
            if (GLib.get_monotonic_time() - this._openedAt < 500000)
                return Clutter.EVENT_PROPAGATE;
            if (event.get_state() & Clutter.ModifierType.MOD4_MASK)
                return Clutter.EVENT_PROPAGATE;

            const ch = String.fromCharCode(event.get_key_unicode()).toLowerCase();
            const hit = ACTIONS.find(a => a.key === ch);
            if (hit) {
                this._pick(hit.id);
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        });
    }

    _pick(id) {
        this.close(global.get_current_time());
        // Let the dialog finish closing so it is not captured in the shot.
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, 200, () => {
            this._onPick(id);
            return GLib.SOURCE_REMOVE;
        });
    }
});

export default class QuickCapExtension extends Extension {
    enable() {
        this._dialog = null;
        this._settings = this.getSettings();
        Main.wm.addKeybinding(
            'open-menu',
            this._settings,
            Meta.KeyBindingFlags.NONE,
            Shell.ActionMode.NORMAL | Shell.ActionMode.OVERVIEW,
            () => this._openMenu());
    }

    disable() {
        Main.wm.removeKeybinding('open-menu');
        this._dialog?.destroy();
        this._dialog = null;
        this._settings = null;
    }

    _openMenu() {
        if (this._dialog)
            return;
        this._dialog = new CaptureMenu(id => this._run(id));
        this._dialog.connect('destroy', () => (this._dialog = null));
        this._dialog.open(global.get_current_time());
    }

    _run(id) {
        console.log(`QuickCap: running action "${id}"`);
        switch (id) {
        case 'shot':
            // In-process call: no portal, no permission gate.
            Main.screenshotUI.open().catch(e => logError(e, 'QuickCap: screenshot UI'));
            break;
        case 'ocr':
            // Start the watcher first so it records the pre-capture clipboard.
            spawn(OCRCLIP);
            Main.screenshotUI.open().catch(e => logError(e, 'QuickCap: OCR capture'));
            break;
        case 'gif':
            spawn(KOOHA);
            break;
        }
    }
}
