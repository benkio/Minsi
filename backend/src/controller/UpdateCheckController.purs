module Controller.UpdateCheckController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Command.Curl (curlGet)
import Config (currentVersion)
import Contracts.Api (UpdateCheckResponse)
import Data.Array (head)
import Data.Bifunctor (lmap)
import Data.Either (Either, either, note)
import Effect (Effect)
import Effect.Class (liftEffect)
import InMemoryDB (Store)
import Node.Express.Handler (Handler)
import Yoga.JSON (readJSON)

type GitHubTag = { name :: String }

tagsUrl :: String
tagsUrl = "https://api.github.com/repos/benkio/minsi/tags"

-- | The name of the first tag in the GitHub tags API reply.
parseLatestTag :: String -> Either String String
parseLatestTag body = do
  tags <- lmap parseError (readJSON body :: Either _ (Array GitHubTag))
  note "No tags found from GitHub API" (_.name <$> head tags)
  where
  parseError err = "Failed to parse GitHub tags JSON: " <> show err <> " body=" <> body

fetchLatestGitHubTag :: Effect (Either String String)
fetchLatestGitHubTag = (_ >>= parseLatestTag) <$> curlGet "minsi" tagsUrl

updateCheckController :: Store -> Handler
updateCheckController _store = do
  eLatest <- liftEffect fetchLatestGitHubTag
  respondJsonPost "/updateCheck" 200
    ( either
        (const { updateAvailable: false, currentVersion, latestVersion: "unknown" })
        (\latestVersion -> { updateAvailable: latestVersion /= currentVersion, currentVersion, latestVersion })
        eLatest :: UpdateCheckResponse
    )
