// How a repository without a name is called by its address: by the host alone,
// since the rest of an address can hold a person's key.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/application/repository_host.dart';

void main() {
  test('it is the host, without the path, the query, a user or a port', () {
    expect(repositoryHostOf('https://h.test/k3y/repo.json'), 'h.test');
    expect(repositoryHostOf('host.test/k3y/repo.json'), 'host.test');
    expect(
      repositoryHostOf('https://user:pa55@h.test:8443/k3y/repo.json?k=K3Y'),
      'h.test',
    );
    expect(repositoryHostOf('stremio://s.test/k3y/manifest.json'), 's.test');
    expect(repositoryHostOf('user:pa55@w.test/k3y?k=K3Y'), 'w.test');
  });

  // Ruling 2J-32 (4): what no host reads from is never shown in its place.
  test('where no host reads, no user, password, port or path stands for it, '
      'and maybe nothing', () {
    expect(repositoryHostOf('h.test:k3y/repo.json'), 'h.test');
    expect(repositoryHostOf('https:k3y/repo.json'), isNot(contains('k3y')));
    expect(repositoryHostOf('//h.test/k3y/repo.json'), 'h.test');
    expect(repositoryHostOf('user:pa55@h.test:k3y/repo.json'), '');
    expect(repositoryHostOf('https://user:pa55@h.test:k3y/repo.json'), '');
    expect(repositoryHostOf('/k3y/repo.json'), '');
    expect(repositoryHostOf('https:///k3y/repo.json'), '');
    expect(repositoryHostOf(''), '');
  });
}
