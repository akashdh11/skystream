/// [text] with only the scheme of each address in it. A player names the address
/// it failed on in its own texts, and that can hold a password or a token. For
/// engine writers: the message of a `Failed` goes through this.
String withoutAddresses(String text) =>
    text.replaceAllMapped(_address, (address) => '${address[1]}…');

/// An address, also one with JSON's escaped slashes. It goes on to a character
/// that no address has.
final _address = RegExp(
  r'([a-z][a-z0-9+.-]{0,20}:(?:\\?/){2})[^\s"<>]*',
  caseSensitive: false,
);
