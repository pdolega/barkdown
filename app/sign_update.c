// Signs updates, see `sign-update.sh`. Runs where a release is made and is no part of
// the app.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "monocypher/monocypher-ed25519.h"
#include "monocypher/monocypher.h"
#include "update_key.h"

static int fail(const char *why) {
    fprintf(stderr, "sign-update: %s\n", why);
    return 1;
}

static void print_base64(const uint8_t *in, size_t n) {
    static const char signs[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    for (size_t i = 0; i < n; i += 3) {
        uint32_t v = (uint32_t)in[i] << 16 | (i + 1 < n ? (uint32_t)in[i + 1] << 8 : 0) | (i + 2 < n ? in[i + 2] : 0);
        putchar(signs[v >> 18]);
        putchar(signs[v >> 12 & 63]);
        putchar(i + 1 < n ? signs[v >> 6 & 63] : '=');
        putchar(i + 2 < n ? signs[v & 63] : '=');
    }
    putchar('\n');
}

static int key_from(const char *hex, uint8_t seed[32]) {
    if (!hex || strspn(hex, "0123456789abcdef") != 64 || hex[64]) return 0;
    for (int i = 0; i < 32; i++) {
        unsigned byte;
        if (sscanf(hex + 2 * i, "%2x", &byte) != 1) return 0;
        seed[i] = (uint8_t)byte;
    }
    return 1;
}

// `public`: what belongs into update_key.h for the key in SHRIKE_UPDATE_SIGNING_KEY.
// `sign FILE`: the signature of the file, in Base64, if the app would take it.
int main(int argc, char **argv) {
    uint8_t seed[32], secret[64], known[32], signature[64];
    const uint8_t built_in[32] = SHRIKE_UPDATE_KEY;
    if (!key_from(getenv("SHRIKE_UPDATE_SIGNING_KEY"), seed)) return fail("SHRIKE_UPDATE_SIGNING_KEY is not a key of 64 hex digits");
    crypto_ed25519_key_pair(secret, known, seed);
    if (argc == 2 && strcmp(argv[1], "public") == 0) {
        for (int i = 0; i < 32; i++) printf("0x%02x%s", known[i], i == 31 ? "\n" : i % 8 == 7 ? ", \\\n" : ", ");
        return 0;
    }
    if (argc != 3 || strcmp(argv[1], "sign") != 0) return fail("use it as: public | sign FILE");
    if (crypto_verify32(known, built_in) != 0) return fail("this is not the key that the app has in app/update_key.h, so it would refuse the update");

    FILE *f = fopen(argv[2], "rb");
    if (!f || fseek(f, 0, SEEK_END) != 0) return fail("the file cannot be read");
    long n = ftell(f);
    rewind(f);
    uint8_t *data = n > 0 ? malloc((size_t)n) : NULL;
    if (!data || fread(data, 1, (size_t)n, f) != (size_t)n) return fail("the file cannot be read");
    fclose(f);
    crypto_ed25519_sign(signature, secret, data, (size_t)n);
    if (crypto_ed25519_check(signature, built_in, data, (size_t)n) != 0) return fail("the signature does not fit");
    print_base64(signature, sizeof signature);
    free(data);
    crypto_wipe(secret, sizeof secret);
    return 0;
}
