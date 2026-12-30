-- | Minimal JSON POST for the Gemini provider (decisions stay in PureScript).
module AutoSub.Http (Header, HttpReply, postJson) where

import Prelude

import Data.Either (Either(..))
import Effect (Effect)
import Effect.Aff (Aff, makeAff, nonCanceler)
import Effect.Exception (error)

type Header = { name :: String, value :: String }

type HttpReply = { status :: Int, body :: String }

postJson :: String -> Array Header -> String -> Int -> Aff HttpReply
postJson url headers body timeoutMs = makeAff \done -> do
  _postJson url headers body timeoutMs (done <<< Right) (done <<< Left <<< error)
  pure nonCanceler

foreign import _postJson :: String -> Array Header -> String -> Int -> (HttpReply -> Effect Unit) -> (String -> Effect Unit) -> Effect Unit
