module Test.Components.HtmlComponentsSpec where

import Prelude

import Components.HtmlComponents (loadComponents)
import Effect (Effect)
import Effect.Class (liftEffect)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

foreign import loadIndexHtmlIntoDom :: Effect Unit

foreign import hasStickyResultVideoAndCopyButton :: Effect Boolean

spec :: Spec Unit
spec = do
  describe "loadComponents" do
    it "returns without crashing against public/index.html" $ liftEffect do
      loadIndexHtmlIntoDom
      void loadComponents

    it "exposes a sticky result video with a copy position button" $ liftEffect do
      loadIndexHtmlIntoDom
      hasSticky <- hasStickyResultVideoAndCopyButton
      hasSticky `shouldEqual` true
