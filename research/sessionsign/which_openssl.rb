# -r this file to print which openssl.bundle a run loaded (to stderr, at exit).
at_exit { warn "openssl: " + ($LOADED_FEATURES.grep(/openssl\.bundle\z/).join(", ")) }
