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

// Let the chooser leave the frame before anything is captured.
const DIALOG_SETTLE_MS = 120;
// The screenshot UI fades its own copy in over 200ms; drop ours after that.
const UNFREEZE_MS = 600;
// Belt and braces: never leave the screen looking frozen.
const FREEZE_TIMEOUT_MS = 30000;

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
    _init() {
        super._init({destroyOnClose: true});
        this.picked = null;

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
        this.picked = id;
        this.close(global.get_current_time());
    }
});

export default class QuickCapExtension extends Extension {
    enable() {
        this._dialog = null;
        this._frozen = null;
        this._freezeWatchdog = 0;
        this._opening = false;
        this._timeouts = new Set();
        this._settings = this.getSettings();
        Main.wm.addKeybinding(
            'open-menu',
            this._settings,
            Meta.KeyBindingFlags.IGNORE_AUTOREPEAT,
            // POPUP as well, otherwise the hotkey does not even fire while a
            // shell menu is open -- and an open menu is what we want to catch.
            Shell.ActionMode.NORMAL | Shell.ActionMode.OVERVIEW | Shell.ActionMode.POPUP,
            () => this._openMenu());
    }

    disable() {
        Main.wm.removeKeybinding('open-menu');
        this._dialog?.destroy();
        this._dialog = null;
        this._unfreeze();
        for (const id of this._timeouts)
            GLib.Source.remove(id);
        this._timeouts.clear();
        this._settings = null;
    }

    _later(ms, fn) {
        const id = GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => {
            this._timeouts.delete(id);
            fn();
            return GLib.SOURCE_REMOVE;
        });
        this._timeouts.add(id);
        return id;
    }

    _cancel(id) {
        if (id && this._timeouts.delete(id))
            GLib.Source.remove(id);
    }

    // Freeze the screen into a full-stage copy BEFORE anything grabs input.
    // Opening any modal breaks the app's popup grab and the menu vanishes, so
    // the menu has to be captured while it is still on screen. The screenshot
    // UI then grabs the stage and picks up this copy, menu and all.
    async _freeze() {
        if (this._frozen)
            return;

        let content;
        try {
            [content] = await new Shell.Screenshot().screenshot_stage_to_content();
        } catch (e) {
            logError(e, 'QuickCap: could not freeze the screen');
            return;
        }

        const frozen = new St.Widget({name: 'quickcap-frozen-screen'});
        frozen.add_constraint(new Clutter.BindConstraint({
            source: global.stage,
            coordinate: Clutter.BindCoordinate.ALL,
        }));
        frozen.set_content(content);

        const {uiGroup, modalDialogGroup} = Main.layoutManager;
        uiGroup.add_child(frozen);
        // Above every window and the panel, below the chooser and the
        // screenshot UI so both still draw on top of it.
        uiGroup.set_child_below_sibling(frozen, modalDialogGroup);

        this._frozen = frozen;
        this._freezeWatchdog = this._later(FREEZE_TIMEOUT_MS, () => this._unfreeze());
    }

    _unfreeze() {
        this._cancel(this._freezeWatchdog);
        this._freezeWatchdog = 0;
        this._frozen?.destroy();
        this._frozen = null;
    }

    async _openMenu() {
        // Also bail while a capture is still in flight: POPUP mode means the
        // hotkey reaches us even with the screenshot UI already up.
        if (this._dialog || this._opening || this._frozen ||
            Main.screenshotUI.visible)
            return;

        this._opening = true;
        try {
            await this._freeze();
            if (!this._settings) {
                // Disabled while the capture was in flight.
                this._unfreeze();
                return;
            }

            const dialog = new CaptureMenu();
            this._dialog = dialog;
            dialog.connect('closed', () => {
                const id = dialog.picked;
                this._later(DIALOG_SETTLE_MS, () => this._run(id));
            });
            dialog.connect('destroy', () => {
                if (this._dialog === dialog)
                    this._dialog = null;
            });
            if (!dialog.open(global.get_current_time())) {
                dialog.destroy();
                this._unfreeze();
            }
        } finally {
            this._opening = false;
        }
    }

    _run(id) {
        console.log(`QuickCap: running action "${id ?? 'none'}"`);
        switch (id) {
        case 'shot':
            this._openScreenshotUI();
            break;
        case 'ocr':
            // Start the watcher first so it records the pre-capture clipboard.
            spawn(OCRCLIP);
            this._openScreenshotUI();
            break;
        case 'gif':
            this._unfreeze();
            spawn(KOOHA);
            break;
        default:
            // Dismissed with Escape.
            this._unfreeze();
        }
    }

    _openScreenshotUI() {
        // In-process call: no portal, no permission gate. Our frozen copy stays
        // up until the UI has faded its own copy in over the top of it.
        Main.screenshotUI.open()
            .catch(e => logError(e, 'QuickCap: screenshot UI'))
            .then(() => this._later(UNFREEZE_MS, () => this._unfreeze()));
    }
}
