#include "sign_in.h"

#include <roapi.h>
#include <windows.networking.connectivity.h>
#include <wrl/client.h>
#include <wrl/wrappers/corewrappers.h>

namespace {

using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HStringReference;
namespace connectivity = ABI::Windows::Networking::Connectivity;

}  // namespace

bool IsSignInWanted() {
  ComPtr<connectivity::INetworkInformationStatics> information;
  if (FAILED(::RoGetActivationFactory(
          HStringReference(
              RuntimeClass_Windows_Networking_Connectivity_NetworkInformation)
              .Get(),
          IID_PPV_ARGS(&information)))) {
    return false;
  }
  // There is none without a network.
  ComPtr<connectivity::IConnectionProfile> profile;
  if (FAILED(information->GetInternetConnectionProfile(&profile)) ||
      profile == nullptr) {
    return false;
  }
  connectivity::NetworkConnectivityLevel level =
      connectivity::NetworkConnectivityLevel_None;
  if (FAILED(profile->GetNetworkConnectivityLevel(&level))) {
    return false;
  }
  return level ==
         connectivity::NetworkConnectivityLevel_ConstrainedInternetAccess;
}
