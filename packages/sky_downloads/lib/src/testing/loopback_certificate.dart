import 'dart:convert';
import 'dart:io';

/// What the test server needs for https on this device: a certificate that was
/// made up for `127.0.0.1` and `localhost`, with its key. It protects nothing,
/// and nobody trusts it but a test that says so.
///
/// It stands here as text because a phone has nothing to make one with. It was
/// made with `openssl req -x509 -newkey ec`, and is good until 2119: from 2019
/// on, since Apple's systems refuse a later one that is good for so long.
SecurityContext loopbackServerContext() => SecurityContext()
  ..useCertificateChainBytes(utf8.encode(_certificate))
  ..usePrivateKeyBytes(utf8.encode(_key));

/// Trusts that certificate and no other.
SecurityContext loopbackClientContext() =>
    SecurityContext()..setTrustedCertificatesBytes(utf8.encode(_certificate));

const String _certificate = '''
-----BEGIN CERTIFICATE-----
MIIBoDCCAUWgAwIBAgIUFzeDVVp5KGfCs3xSSwA9YMRLkQ8wCgYIKoZIzj0EAwIw
HDEaMBgGA1UEAwwRbWFkZSB1cCBmb3IgdGVzdHMwIBcNMTkwMTAxMDAwMDAwWhgP
MjExOTAxMDEwMDAwMDBaMBwxGjAYBgNVBAMMEW1hZGUgdXAgZm9yIHRlc3RzMFkw
EwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEbhUAAppigzaQ1RICZ9Q2IadNnmxMhJQ0
Deg83f1H0Ll/z8hbRm59KMsP8hs61j7OcRaCs0LIi13Y50oRVXyEXKNjMGEwHQYD
VR0OBBYEFGa3hNvzeISbMa2MoTlxkkK9pxB/MBoGA1UdEQQTMBGHBH8AAAGCCWxv
Y2FsaG9zdDATBgNVHSUEDDAKBggrBgEFBQcDATAPBgNVHRMBAf8EBTADAQH/MAoG
CCqGSM49BAMCA0kAMEYCIQC1TUMsGAbpbz8kVI00cbePSrQHnyXXlxLEeu9nol7h
SgIhAIyOVgrsb1ibPhIHQmxz4uRag0Lt86ob2/tAFUL8rcDQ
-----END CERTIFICATE-----
''';

const String _key = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgi9YaskNFQKPeXNfJ
CoBacIJ0Nqy+uKQCGK69VzOsaDChRANCAARuFQACmmKDNpDVEgJn1DYhp02ebEyE
lDQN6Dzd/UfQuX/PyFtGbn0oyw/yGzrWPs5xFoKzQsiLXdjnShFVfIRc
-----END PRIVATE KEY-----
''';
