/* Extract X.509 certificate in DER form from PKCS#11 or PEM.
 *
 * Copyright © 2014-2015 Red Hat, Inc. All Rights Reserved.
 * Copyright © 2015      Intel Corporation.
 *
 * Authors: David Howells <dhowells@redhat.com>
 *          David Woodhouse <dwmw2@infradead.org>
 *
 * Changes:
 *      - Ported to OpenSSL 3
 *        ubelstahl <ubelstahl@disroot.org>
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public License
 * as published by the Free Software Foundation; either version 2.1
 * of the licence, or (at your option) any later version.
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <err.h>
#include <openssl/bio.h>
#include <openssl/pem.h>
#include <openssl/err.h>
#include <openssl/ui.h>
#include <openssl/store.h>
#include <openssl/x509.h>

#define PKEY_ID_PKCS7 2

static __attribute__((noreturn))
void format(void)
{
	fprintf(stderr,
		"Usage: scripts/extract-cert <source> <dest>\n");
	exit(2);
}

static void display_openssl_errors(int l)
{
	const char *file;
	const char *func;
	const char *data;
	int flags;
	char buf[160];
	unsigned long e;
	int line;

	if (ERR_peek_error() == 0)
		return;
	fprintf(stderr, "At %s:%d:\n", __FILE__, l);

	while ((e = ERR_get_error_all(&file, &line, &func, &data, &flags))) {
		ERR_error_string_n(e, buf, sizeof(buf));
		fprintf(stderr, "- SSL %s: %s:%d (%s)\n", buf, file, line,
			func && *func ? func : "");
	}
}

static void drain_openssl_errors(void)
{
	const char *file;
	const char *func;
	const char *data;
	int flags;
	int line;

	if (ERR_peek_error() == 0)
		return;
	while (ERR_get_error_all(&file, &line, &func, &data, &flags)) {}
}

#define ERR(cond, fmt, ...)				\
	do {						\
		bool __cond = (cond);			\
		display_openssl_errors(__LINE__);	\
		if (__cond) {				\
			err(1, fmt, ## __VA_ARGS__);	\
		}					\
	} while (0)

static const char *key_pass;
static BIO *wb;
static char *cert_dst;
int kbuild_verbose;

static int ui_read_pin(UI *ui, UI_STRING *uis)
{
	if (UI_get_string_type(uis) == UIT_PROMPT ||
	    UI_get_string_type(uis) == UIT_VERIFY) {
		if (key_pass) {
			UI_set_result(ui, uis, key_pass);
			return 1;
		}
	}
	return UI_method_get_reader(UI_OpenSSL())(ui, uis);
}

static UI_METHOD *create_pin_ui_method(void)
{
	UI_METHOD *method = UI_create_method("extract-cert PIN method");

	ERR(!method, "UI_create_method");
	ERR(UI_method_set_reader(method, ui_read_pin) < 0,
	    "UI_method_set_reader");
	return method;
}

static void write_cert(X509 *x509)
{
	char buf[200];

	if (!wb) {
		wb = BIO_new_file(cert_dst, "wb");
		ERR(!wb, "%s", cert_dst);
	}
	X509_NAME_oneline(X509_get_subject_name(x509), buf, sizeof(buf));
	ERR(!i2d_X509_bio(wb, x509), "%s", cert_dst);
	if (kbuild_verbose)
		fprintf(stderr, "Extracted cert: %s\n", buf);
}

int main(int argc, char **argv)
{
	char *cert_src;

	ERR_clear_error();

	kbuild_verbose = atoi(getenv("KBUILD_VERBOSE") ?: "0");
	key_pass = getenv("KBUILD_SIGN_PIN");

	if (argc != 3)
		format();

	cert_src = argv[1];
	cert_dst = argv[2];

	if (!cert_src[0]) {
		/* Invoked with no input; create empty file */
		FILE *f = fopen(cert_dst, "wb");
		ERR(!f, "%s", cert_dst);
		fclose(f);
		exit(0);
	} else if (!strncmp(cert_src, "pkcs11:", 7)) {
		UI_METHOD *ui_method = create_pin_ui_method();
		OSSL_STORE_CTX *store;
		bool found = false;

		store = OSSL_STORE_open(cert_src, ui_method, NULL, NULL, NULL);
		ERR(!store, "OSSL_STORE_open(%s)", cert_src);

		while (!OSSL_STORE_eof(store)) {
			OSSL_STORE_INFO *info = OSSL_STORE_load(store);

			if (!info) {
				if (OSSL_STORE_error(store))
					ERR(1, "OSSL_STORE_load(%s)", cert_src);
				break;
			}

			if (OSSL_STORE_INFO_get_type(info) == OSSL_STORE_INFO_CERT) {
				X509 *x509 = OSSL_STORE_INFO_get0_CERT(info);

				ERR(!x509, "OSSL_STORE_INFO_get0_CERT");
				write_cert(x509);
				found = true;
			}

			OSSL_STORE_INFO_free(info);
		}

		ERR(!found, "Get X.509 from PKCS#11");
		OSSL_STORE_close(store);
		UI_destroy_method(ui_method);
	} else {
		BIO *b;
		X509 *x509;

		b = BIO_new_file(cert_src, "rb");
		ERR(!b, "%s", cert_src);

		while (1) {
			x509 = PEM_read_bio_X509(b, NULL, NULL, NULL);
			if (wb && !x509) {
				unsigned long err = ERR_peek_last_error();
				if (ERR_GET_LIB(err) == ERR_LIB_PEM &&
				    ERR_GET_REASON(err) == PEM_R_NO_START_LINE) {
					ERR_clear_error();
					break;
				}
			}
			ERR(!x509, "%s", cert_src);
			write_cert(x509);
			X509_free(x509);
		}

		BIO_free(b);
	}

	drain_openssl_errors();
	BIO_free(wb);

	return 0;
}
