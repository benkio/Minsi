module Test.Components.HtmlComponentsSpec where

import Prelude

import Components.HtmlComponents (HtmlInputs(..), loadComponents, localFileInputSourceValue, showLocalfileInput, youtubeUrlInputSourceValue)
import Effect (Effect)
import Effect.Class (liftEffect)
import Handlers.InputVideo.InputSourceHandler (resetInputSourceToDefault)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Web.DOM.DOMTokenList as DOMTokenList
import Web.DOM.Element as Element
import Web.HTML.HTMLButtonElement as HB
import Web.HTML.HTMLInputElement as HI
import Web.HTML.HTMLSelectElement as HS

foreign import loadIndexHtmlIntoDom :: Effect Unit
foreign import hasStickyResultVideoAndCopyButton :: Effect Boolean

hasClass :: String -> Element.Element -> Effect Boolean
hasClass className element = do
  classList <- Element.classList element
  DOMTokenList.contains classList className

foreign import hasStickyResultVideoAndCopyButton :: Effect Boolean

spec :: Spec Unit
spec = do
  describe "loadComponents" do
    it "returns without crashing against public/index.html" $ liftEffect do
      loadIndexHtmlIntoDom
      void loadComponents
  describe "resetInputSourceToDefault" do
    it "restores the YouTube URL input after a restored local-file selection" $ liftEffect do
      loadIndexHtmlIntoDom
      components <- loadComponents
      let inputs@(HtmlInputs { inputSource, youtubeUrl, localFile, downloadFullButton }) = components.htmlInputs
      -- Simulate the browser restoring the source selection on refresh while
      -- the file picker stays hidden (as it is in public/index.html).
      HS.setValue localFileInputSourceValue inputSource
      HI.setValue "https://www.youtube.com/watch?v=restored" youtubeUrl
      showLocalfileInput inputs
      resetInputSourceToDefault inputs
      selected <- HS.value inputSource
      selected `shouldEqual` youtubeUrlInputSourceValue
      url <- HI.value youtubeUrl
      url `shouldEqual` ""
      localFileHidden <- hasClass "d-none" (HI.toElement localFile)
      localFileHidden `shouldEqual` true
      urlHidden <- hasClass "d-none" (HI.toElement youtubeUrl)
      urlHidden `shouldEqual` false
      downloadButtonHidden <- hasClass "d-none" (HB.toElement downloadFullButton)
      downloadButtonHidden `shouldEqual` false

    it "exposes a sticky result video with a copy position button" $ liftEffect do
      loadIndexHtmlIntoDom
      hasSticky <- hasStickyResultVideoAndCopyButton
      hasSticky `shouldEqual` true
