/*
 * reboot_gm9.c — reboot the 3DS straight into GodMode9_RefFix (Checkpoint script, 3DS)
 *
 * Luma3DS has no way for an app to say "boot this payload next": it picks a
 * payload only from the buttons held while the console starts. So this script
 * finds GodMode9_RefFix.firm in /luma/payloads/, works out which button boots
 * it (START for the payload menu, or the hotkey its name carries, such as X for
 * x_GodMode9_RefFix.firm), tells you, and reboots the console with sys_reboot().
 * Keep that button held from the moment you confirm until GodMode9 appears.
 *
 * Tip: rename the file to x_GodMode9_RefFix.firm (or y_, b_) to boot it with a
 * single button even when you have other payloads. update_reffix keeps that
 * name when it updates the file.
 */

#include <checkpoint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define PAYLOADS "/luma/payloads"
#define BASENAME "GodMode9_RefFix.firm"
#define PATHN    512
#define NAMEN    160

/* Does `name` end in BASENAME, case-insensitively? (x_GodMode9_RefFix.firm too) */
int is_reffix(char* name)
{
    char* base = BASENAME;
    int n      = strlen(name);
    int b      = strlen(base);
    if (n < b) {
        return 0;
    }
    int i = 0;
    while (i < b) {
        if (tolower(name[n - b + i]) != tolower(base[i])) {
            return 0;
        }
        i = i + 1;
    }
    /* exactly the name, or a hotkey prefix ending in '_' */
    return n == b || name[n - b - 1] == '_';
}

/* Does `name` end in ".firm", case-insensitively? */
int is_firm(char* name)
{
    char* ext = ".firm";
    int n     = strlen(name);
    if (n < 6) {
        return 0;
    }
    int i = 0;
    while (i < 5) {
        if (tolower(name[n - 5 + i]) != ext[i]) {
            return 0;
        }
        i = i + 1;
    }
    return 1;
}

void basename_of(char* full, char* dst, int size)
{
    int last = -1;
    int i    = 0;
    while (full[i] != '\0') {
        if (full[i] == '/') {
            last = i;
        }
        i = i + 1;
    }
    int j = 0;
    while (full[last + 1 + j] != '\0' && j < size - 1) {
        dst[j] = full[last + 1 + j];
        j      = j + 1;
    }
    dst[j] = '\0';
}

/*
 * The button(s) Luma3DS boots `name` with, written into `dst`, or "" if the
 * name carries no hotkey. Luma matches "<button>_*.firm": B, X, Y and the D-Pad
 * work alone; A, R, START and SELECT need L held as well.
 */
void hotkey_of(char* name, char* dst)
{
    char pre[16];
    int i = 0;
    while (name[i] != '\0' && name[i] != '_' && i < 15) {
        pre[i] = tolower(name[i]);
        i      = i + 1;
    }
    pre[i] = '\0';
    dst[0] = '\0';
    if (name[i] != '_') {
        return;
    }
    if (strcmp(pre, "b") == 0) {
        strcpy(dst, "B");
    }
    else if (strcmp(pre, "x") == 0) {
        strcpy(dst, "X");
    }
    else if (strcmp(pre, "y") == 0) {
        strcpy(dst, "Y");
    }
    else if (strcmp(pre, "up") == 0) {
        strcpy(dst, "D-Pad Up");
    }
    else if (strcmp(pre, "down") == 0) {
        strcpy(dst, "D-Pad Down");
    }
    else if (strcmp(pre, "left") == 0) {
        strcpy(dst, "D-Pad Left");
    }
    else if (strcmp(pre, "right") == 0) {
        strcpy(dst, "D-Pad Right");
    }
    else if (strcmp(pre, "a") == 0) {
        strcpy(dst, "L + A");
    }
    else if (strcmp(pre, "r") == 0) {
        strcpy(dst, "L + R");
    }
    else if (strcmp(pre, "start") == 0) {
        strcpy(dst, "L + START");
    }
    else if (strcmp(pre, "select") == 0) {
        strcpy(dst, "L + SELECT");
    }
}

int main(int argc, char** argv)
{
    char found[NAMEN];
    found[0]  = '\0';
    int firms = 0;

    struct directory* d = read_directory(PAYLOADS);
    int i;
    for (i = 0; d != NULL && i < d->count; i++) {
        char nm[NAMEN];
        basename_of(d->files[i], nm, NAMEN);
        if (nm[0] == '.' || !is_firm(nm)) {
            continue;
        }
        firms = firms + 1;
        if (found[0] == '\0' && is_reffix(nm)) {
            strcpy(found, nm);
        }
    }
    if (d != NULL) {
        delete_directory(d);
    }

    if (found[0] == '\0') {
        char miss[256];
        sprintf(miss, "GodMode9_RefFix.firm is not in\n%s/.\n\nRun update_reffix first.", PAYLOADS);
        script_log(miss);
        gui_message(miss);
        return 1;
    }

    char key[32];
    hotkey_of(found, key);

    char how[200];
    if (key[0] != '\0') {
        sprintf(how, "Hold %s from now\nuntil GodMode9 appears.", key);
    }
    else if (firms == 1) {
        strcpy(how, "Hold START from now\nuntil GodMode9 appears.");
    }
    else {
        strcpy(how, "Hold START from now until the Luma\npayload menu appears, then pick\nGodMode9_RefFix.");
    }

    char line[NAMEN + 64];
    sprintf(line, "payload: %s/%s (%d .firm in the folder)", PAYLOADS, found, firms);
    script_log(line);

    char ask[512];
    sprintf(ask, "Reboot into GodMode9?\n\n%s\n\nAnything not saved in other apps\nwill be lost.", how);
    if (!gui_confirm(ask)) {
        script_log("cancelled");
        return 0;
    }

    gui_status("Rebooting...");
    script_log("rebooting");
    int r = sys_reboot();
    if (r != 0) {
        char err[128];
        sprintf(err, "The console refused to reboot\n(error %d).", r);
        script_log(err);
        gui_message(err);
        return 1;
    }
    /* the app closes by itself in a moment; nothing more to do */
    return 0;
}
