// quietshot — suppress the GNOME screenshot "flash" (the white blink shown on
// every capture, including via the Screenshot portal that quietshot uses) so
// unattended/automated captures are visually silent. Purely cosmetic: it
// no-ops the Flashspot's visual while still completing the capture callback,
// and restores the original on disable(). If GNOME's internal API moves, it
// logs and no-ops itself rather than breaking the shell.
import * as Screenshot from 'resource:///org/gnome/shell/ui/screenshot.js';

export default class NoScreenshotFlash {
    enable() {
        this._orig = null;
        try {
            if (Screenshot.Flashspot && Screenshot.Flashspot.prototype.fire) {
                this._orig = Screenshot.Flashspot.prototype.fire;
                Screenshot.Flashspot.prototype.fire = function (doneCallback) {
                    // Skip the flash animation entirely; clean up + notify.
                    try {
                        this.destroy();
                    } catch (e) {
                        // ignore
                    }
                    if (doneCallback)
                        doneCallback();
                };
            } else {
                logError(new Error('Flashspot.fire not found'),
                    'quietshot: GNOME screenshot API changed; flash not patched');
            }
        } catch (e) {
            logError(e, 'quietshot: failed to patch screenshot flash');
        }
    }

    disable() {
        try {
            if (this._orig)
                Screenshot.Flashspot.prototype.fire = this._orig;
        } catch (e) {
            // ignore
        }
        this._orig = null;
    }
}
