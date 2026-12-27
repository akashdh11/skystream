/// Certificates for the tests of TLS connections, made for them and used nowhere
/// else. Both are their own authority. They run out in 2126, and begin in 2019:
/// of a later one macOS takes 825 days at most.
library;

import 'dart:convert' show ascii;
import 'dart:io' show SecurityContext;

/// The service's: for `dns.example`, `cloudflare-dns.com` and `127.0.0.1`.
SecurityContext serviceTls() => _serverOf(_serviceCertificate, _serviceKey);

/// Somebody else's: for `elsewhere.example`. [trustsBoth] trusts it, so what
/// keeps it from passing for the service is its name.
SecurityContext impostorTls() => _serverOf(_impostorCertificate, _impostorKey);

/// A client that trusts both, and nobody else.
final SecurityContext trustsBoth = SecurityContext(withTrustedRoots: false)
  ..setTrustedCertificatesBytes(ascii.encode(_serviceCertificate))
  ..setTrustedCertificatesBytes(ascii.encode(_impostorCertificate));

SecurityContext _serverOf(String certificate, String key) =>
    SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(ascii.encode(certificate))
      ..usePrivateKeyBytes(ascii.encode(key));

const String _serviceCertificate = '''
-----BEGIN CERTIFICATE-----
MIIBqDCCAU+gAwIBAgIUaTmecxuJZrjA7fUPj0dncyUSMQowCgYIKoZIzj0EAwIw
FjEUMBIGA1UEAwwLZG5zLmV4YW1wbGUwIBcNMTkwMTAxMDAwMDAwWhgPMjEyNjAx
MDEwMDAwMDBaMBYxFDASBgNVBAMMC2Rucy5leGFtcGxlMFkwEwYHKoZIzj0CAQYI
KoZIzj0DAQcDQgAE4YEcGXPUEavVIVkJlPCC3I5LAaMLq5a8Ztxx2fEJ2eYoNncL
2dWTyfNoZ9nvVtk3kIholKs1gHxOCkphyc03t6N5MHcwHQYDVR0OBBYEFJ2V6gKY
7c4VCTBl0Sbsf2CK8swDMA8GA1UdEwEB/wQFMAMBAf8wMAYDVR0RBCkwJ4ILZG5z
LmV4YW1wbGWCEmNsb3VkZmxhcmUtZG5zLmNvbYcEfwAAATATBgNVHSUEDDAKBggr
BgEFBQcDATAKBggqhkjOPQQDAgNHADBEAiAyCpOY61gH7w+SVbfBbnPSwBmFROKI
ZrF1N6eA4rA9agIgS3yRczk6bEya3ctSVbta8646Ijqe5+pZutDrWpGjoLc=
-----END CERTIFICATE-----
''';

const String _serviceKey = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQg6/KtXKJRGU+l7ZAC
IHCDhB/jgKXc9a2AnCw6Nd4jGE2hRANCAAThgRwZc9QRq9UhWQmU8ILcjksBowur
lrxm3HHZ8QnZ5ig2dwvZ1ZPJ82hn2e9W2TeQiGiUqzWAfE4KSmHJzTe3
-----END PRIVATE KEY-----
''';

const String _impostorCertificate = '''
-----BEGIN CERTIFICATE-----
MIIBojCCAUegAwIBAgIURYB1EWmXTv3NfTQleIdJwNrOQ8QwCgYIKoZIzj0EAwIw
HDEaMBgGA1UEAwwRZWxzZXdoZXJlLmV4YW1wbGUwIBcNMTkwMTAxMDAwMDAwWhgP
MjEyNjAxMDEwMDAwMDBaMBwxGjAYBgNVBAMMEWVsc2V3aGVyZS5leGFtcGxlMFkw
EwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEQu+OTxrRhAqGMfgFVKzrl1nTIrgO4VdD
gCYInje1czY3PPsfleCJ269TxavZseg0VJbv4KL3qTRQSAqf+J4caaNlMGMwHQYD
VR0OBBYEFLk2MOEqh6eRDr6hL5mVWGYp1OxBMA8GA1UdEwEB/wQFMAMBAf8wHAYD
VR0RBBUwE4IRZWxzZXdoZXJlLmV4YW1wbGUwEwYDVR0lBAwwCgYIKwYBBQUHAwEw
CgYIKoZIzj0EAwIDSQAwRgIhAOS0xjHYsPyahNn7MNzknljuQin17DRC5RRGKsgu
M656AiEA9r8rEBBXmo4KjRL+X/XRa27k0JnF239JPZCoEnXAEWY=
-----END CERTIFICATE-----
''';

const String _impostorKey = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQge4p8fyNMyj64exSN
7/XUt69fy8zlFnJkSC8IbeMPyI6hRANCAARC745PGtGECoYx+AVUrOuXWdMiuA7h
V0OAJgieN7VzNjc8+x+V4Inbr1PFq9mx6DRUlu/govepNFBICp/4nhxp
-----END PRIVATE KEY-----
''';
