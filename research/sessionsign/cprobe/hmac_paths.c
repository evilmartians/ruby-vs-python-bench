/* Instruction-count probe: one HMAC-SHA256 of a 144-byte message with a 50-byte
 * key, the shape of SessionSign, through each OpenSSL call sequence.
 * Usage: ./hmac_paths PATH N   (run under /usr/bin/time -l; subtract N=0)
 *   gem_today   EVP_PKEY_new_raw_private_key + EVP_DigestSignInit + Update + Final
 *               (OpenSSL::HMAC.hexdigest in ruby/openssl 4.1.0)
 *   gem_dup     EVP_MD_CTX_copy of a keyed DigestSign ctx + Update + Final
 *               (hmac.dup.update(data).hexdigest, Rails MessageVerifier on main)
 *   hmac_oneshot HMAC() (the patch; EVP_Q_mac on OpenSSL 3)
 *   evp_mac_new EVP_MAC_CTX_new(cached EVP_MAC) + EVP_MAC_init(key, digest) +
 *               update + EVP_MAC_CTX_dup + final (CPython hmac.new(...).hexdigest)
 *   evp_mac_dup EVP_MAC_CTX_dup(keyed template) + update + final (an OpenSSL 3 only
 *               keyed-template path)
 *   md_template two pre-keyed EVP_MD_CTX (ipad/opad) copied per call, RFC 2104 at
 *               the digest level; works on every library, no MAC API
 */
#include <openssl/core_names.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char KEY[] = "s3cr3t-key-base-for-the-benchmark-0123456789abcdef";
static unsigned char msg[144];
static volatile unsigned char sink;

int main(int argc, char **argv) {
    const char *path = argv[1];
    long n = atol(argv[2]);
    size_t klen = strlen(KEY);
    unsigned char out[EVP_MAX_MD_SIZE];
    size_t outlen;
    unsigned int ulen;
    memset(msg, 'e', sizeof msg);
    const EVP_MD *md = EVP_get_digestbyname("SHA256");
    EVP_MAC *mac = EVP_MAC_fetch(NULL, "HMAC", NULL);
    OSSL_PARAM params[] = { OSSL_PARAM_utf8_string(OSSL_MAC_PARAM_DIGEST, "SHA256", 6), OSSL_PARAM_END };
    /* templates */
    EVP_PKEY *pk = EVP_PKEY_new_raw_private_key(EVP_PKEY_HMAC, NULL, (const unsigned char *)KEY, klen);
    EVP_MD_CTX *signtpl = EVP_MD_CTX_new();
    EVP_DigestSignInit(signtpl, NULL, md, NULL, pk);
    EVP_MAC_CTX *mactpl = EVP_MAC_CTX_new(mac);
    EVP_MAC_init(mactpl, (const unsigned char *)KEY, klen, params);
    unsigned char k[64] = {0}, ipad[64], opad[64];
    memcpy(k, KEY, klen);
    for (int i = 0; i < 64; i++) { ipad[i] = k[i] ^ 0x36; opad[i] = k[i] ^ 0x5c; }
    EVP_MD_CTX *itpl = EVP_MD_CTX_new(), *otpl = EVP_MD_CTX_new();
    EVP_DigestInit_ex(itpl, md, NULL); EVP_DigestUpdate(itpl, ipad, 64);
    EVP_DigestInit_ex(otpl, md, NULL); EVP_DigestUpdate(otpl, opad, 64);

    /* reference output */
    unsigned char ref[32];
    HMAC(md, KEY, (int)klen, msg, sizeof msg, ref, &ulen);

    for (long i = 0; i < n; i++) {
        if (!strcmp(path, "gem_today")) {
            EVP_PKEY *p = EVP_PKEY_new_raw_private_key(EVP_PKEY_HMAC, NULL, (const unsigned char *)KEY, klen);
            EVP_MD_CTX *c = EVP_MD_CTX_new();
            EVP_DigestSignInit(c, NULL, md, NULL, p);
            EVP_PKEY_free(p);
            EVP_DigestSignUpdate(c, msg, sizeof msg);
            outlen = sizeof out;
            EVP_DigestSignFinal(c, out, &outlen);
            EVP_MD_CTX_free(c);
        } else if (!strcmp(path, "gem_dup")) {
            EVP_MD_CTX *c = EVP_MD_CTX_new();
            EVP_MD_CTX_copy(c, signtpl);
            EVP_DigestSignUpdate(c, msg, sizeof msg);
            outlen = sizeof out;
            EVP_DigestSignFinal(c, out, &outlen);
            EVP_MD_CTX_free(c);
        } else if (!strcmp(path, "hmac_oneshot")) {
            HMAC(md, KEY, (int)klen, msg, sizeof msg, out, &ulen);
        } else if (!strcmp(path, "evp_mac_new")) {
            EVP_MAC_CTX *c = EVP_MAC_CTX_new(mac);
            EVP_MAC_init(c, (const unsigned char *)KEY, klen, params);
            EVP_MAC_update(c, msg, sizeof msg);
            EVP_MAC_CTX *d = EVP_MAC_CTX_dup(c);
            EVP_MAC_final(d, out, &outlen, sizeof out);
            EVP_MAC_CTX_free(d);
            EVP_MAC_CTX_free(c);
        } else if (!strcmp(path, "evp_mac_dup")) {
            EVP_MAC_CTX *c = EVP_MAC_CTX_dup(mactpl);
            EVP_MAC_update(c, msg, sizeof msg);
            EVP_MAC_final(c, out, &outlen, sizeof out);
            EVP_MAC_CTX_free(c);
        } else if (!strcmp(path, "md_template")) {
            unsigned char inner[32];
            EVP_MD_CTX *c = EVP_MD_CTX_new();
            EVP_MD_CTX_copy_ex(c, itpl);
            EVP_DigestUpdate(c, msg, sizeof msg);
            EVP_DigestFinal_ex(c, inner, &ulen);
            EVP_MD_CTX_copy_ex(c, otpl);
            EVP_DigestUpdate(c, inner, 32);
            EVP_DigestFinal_ex(c, out, &ulen);
            EVP_MD_CTX_free(c);
        } else { fprintf(stderr, "unknown path\n"); return 2; }
        if (memcmp(out, ref, 32)) { fprintf(stderr, "%s: wrong output\n", path); return 1; }
        sink ^= out[0];
    }
    return 0;
}
