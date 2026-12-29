module Config where

import Contracts.Api (ConfigResponse)
import Effect (Effect)
import Effect.Ref (Ref)
import Effect.Ref as Ref
import Effect.Unsafe (unsafePerformEffect)
import Prelude (Unit)

backendUrl :: String
backendUrl = "/"

-- | Non-secret backend configuration loaded at startup (#187). It stays off
-- | until GET /config answers, so no automatic subtitle control is shown by
-- | default.
type AutoSubClientConfig = ConfigResponse

defaultAutoSubClientConfig :: AutoSubClientConfig
defaultAutoSubClientConfig =
  { autosubProvider: "off"
  , autosubEnabled: false
  , autosubMaxSeconds: 25
  }

autoSubClientConfigRef :: Ref AutoSubClientConfig
autoSubClientConfigRef = unsafePerformEffect (Ref.new defaultAutoSubClientConfig)

setAutoSubClientConfig :: AutoSubClientConfig -> Effect Unit
setAutoSubClientConfig config = Ref.write config autoSubClientConfigRef

getAutoSubClientConfig :: Effect AutoSubClientConfig
getAutoSubClientConfig = Ref.read autoSubClientConfigRef
