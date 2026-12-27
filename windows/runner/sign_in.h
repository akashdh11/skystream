#ifndef RUNNER_SIGN_IN_H_
#define RUNNER_SIGN_IN_H_

// Whether Windows has found a page to sign in at in front of the network in use,
// as a hotel's Wi-Fi has one. False also where Windows doesn't say. COM has to be
// initialized on the calling thread.
bool IsSignInWanted();

#endif  // RUNNER_SIGN_IN_H_
