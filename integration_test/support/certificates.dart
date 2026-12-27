import 'dart:convert';
import 'dart:io';

/// The certificates that a site on this device can show, for `127.0.0.1` and
/// `localhost`. All were made up for the tests, with one key that protects
/// nothing.
enum SiteCertificate {
  /// Good until 2119, and signed by [testAuthority].
  good(_good),

  /// Signed by [testAuthority] as well, but it ran out in 2020.
  expired(_expired),

  /// Good until 2119, and signed by nobody but itself.
  selfSigned(_selfSigned);

  const SiteCertificate(this._text);
  final String _text;

  /// What a server needs to show it.
  SecurityContext get context => SecurityContext(withTrustedRoots: false)
    ..useCertificateChainBytes(utf8.encode(_text))
    ..usePrivateKeyBytes(utf8.encode(_key));
}

/// Who signed [SiteCertificate.good] and [SiteCertificate.expired]. No device
/// trusts it by itself. Its key was thrown away.
const testAuthority = '''
-----BEGIN CERTIFICATE-----
MIIBbDCCARKgAwIBAgICEAAwCgYIKoZIzj0EAwIwHDEaMBgGA1UEAwwRTWFkZSB1
cCBmb3IgdGVzdHMwIBcNMTkwMTAxMDAwMDAwWhgPMjExOTAxMDEwMDAwMDBaMBwx
GjAYBgNVBAMMEU1hZGUgdXAgZm9yIHRlc3RzMFkwEwYHKoZIzj0CAQYIKoZIzj0D
AQcDQgAExF0ZDz3cTey6pCFBcKqfohRR/6tY1gGYZO9PlcrTMwuDTrGGOhYcXjAS
gl6azK0JtUVgnl3l5ei6gyT1I/SboaNCMEAwDwYDVR0TAQH/BAUwAwEB/zAOBgNV
HQ8BAf8EBAMCAQYwHQYDVR0OBBYEFCaFFEZ4xne2B4X2uYUOEkHXR1/MMAoGCCqG
SM49BAMCA0gAMEUCIQCHOtUfso6G0G2GeDwrnWaw2ulEcTzIqtPyhXNiYzpzOwIg
Dh1tQSboBPnzH7keHwd+CS8wD7IYdIKZ9JmYhGXuP2E=
-----END CERTIFICATE-----
''';

const _good = '''
-----BEGIN CERTIFICATE-----
MIIBtDCCAVugAwIBAgICEAEwCgYIKoZIzj0EAwIwHDEaMBgGA1UEAwwRTWFkZSB1
cCBmb3IgdGVzdHMwIBcNMTkwMTAxMDAwMDAwWhgPMjExOTAxMDEwMDAwMDBaMBQx
EjAQBgNVBAMMCTEyNy4wLjAuMTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABPcD
YkL+/BVejd05YsJfQ7NEOWYu7AsBmCWgRvlr0X4RmylpUydFuLsM7xoIFZgOBDpr
Cd5qdqARI9hUzkT5Z/GjgZIwgY8wDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMC
B4AwEwYDVR0lBAwwCgYIKwYBBQUHAwEwGgYDVR0RBBMwEYIJbG9jYWxob3N0hwR/
AAABMB0GA1UdDgQWBBRfuuoLk1l8qz+EDb9ZbeXrxFJvbTAfBgNVHSMEGDAWgBQm
hRRGeMZ3tgeF9rmFDhJB10dfzDAKBggqhkjOPQQDAgNHADBEAiAlx6AMN5ulr6dd
OU8q8FkkxD4bt6r9MoTdQuUeqTS5ggIgdEEzT3EqrB3ggG4eZLlZWztiqSoAmM1B
kSMK61kPk2Q=
-----END CERTIFICATE-----
''';

const _expired = '''
-----BEGIN CERTIFICATE-----
MIIBsjCCAVmgAwIBAgICEAIwCgYIKoZIzj0EAwIwHDEaMBgGA1UEAwwRTWFkZSB1
cCBmb3IgdGVzdHMwHhcNMTkwMTAxMDAwMDAwWhcNMjAwMTAxMDAwMDAwWjAUMRIw
EAYDVQQDDAkxMjcuMC4wLjEwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAT3A2JC
/vwVXo3dOWLCX0OzRDlmLuwLAZgloEb5a9F+EZspaVMnRbi7DO8aCBWYDgQ6awne
anagESPYVM5E+Wfxo4GSMIGPMAwGA1UdEwEB/wQCMAAwDgYDVR0PAQH/BAQDAgeA
MBMGA1UdJQQMMAoGCCsGAQUFBwMBMBoGA1UdEQQTMBGCCWxvY2FsaG9zdIcEfwAA
ATAdBgNVHQ4EFgQUX7rqC5NZfKs/hA2/WW3l68RSb20wHwYDVR0jBBgwFoAUJoUU
RnjGd7YHhfa5hQ4SQddHX8wwCgYIKoZIzj0EAwIDRwAwRAIgBF5ejq2aSexnpWLb
xcvXIS5OHyv2eLI2rZrm8e9LDsECIGzsA0Mbj+X5R0Lptnd9Vy7t+Jtt99tIq0t0
Y4/aHdMx
-----END CERTIFICATE-----
''';

const _selfSigned = '''
-----BEGIN CERTIFICATE-----
MIIBajCCARGgAwIBAgICEAMwCgYIKoZIzj0EAwIwFDESMBAGA1UEAwwJMTI3LjAu
MC4xMCAXDTE5MDEwMTAwMDAwMFoYDzIxMTkwMTAxMDAwMDAwWjAUMRIwEAYDVQQD
DAkxMjcuMC4wLjEwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAT3A2JC/vwVXo3d
OWLCX0OzRDlmLuwLAZgloEb5a9F+EZspaVMnRbi7DO8aCBWYDgQ6awneanagESPY
VM5E+Wfxo1EwTzAMBgNVHRMBAf8EAjAAMA4GA1UdDwEB/wQEAwIHgDATBgNVHSUE
DDAKBggrBgEFBQcDATAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwCgYIKoZI
zj0EAwIDRwAwRAIgSR/3MJnc9AiQbWiTpVGSU/X+cjxj8Qlww71wRnM49ZICIFVf
7eCOtwPbQBeQwFMqyy3bP0YdfJC9qPvBAXK/EmNa
-----END CERTIFICATE-----
''';

const _key = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgqdi51M14t0m86UAZ
CVlZWIYXXZCkm/3WN3Jic1mWWxGhRANCAAT3A2JC/vwVXo3dOWLCX0OzRDlmLuwL
AZgloEb5a9F+EZspaVMnRbi7DO8aCBWYDgQ6awneanagESPYVM5E+Wfx
-----END PRIVATE KEY-----
''';
