module Test.Components.ToastSpec where

import Prelude

import Components.Toast (messageLines, toastPlan)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "Toast" do
  it "splits messages on <br> and turns URLs into links" do
    messageLines "Failed<br>https://example.com/a<br>see http-docs"
      `shouldEqual`
        [ { text: "Failed", isLink: false }
        , { text: "https://example.com/a", isLink: true }
        , { text: "see http-docs", isLink: false }
        ]

  it "styles success and error toasts and auto-hides unless sticky" do
    let success = toastPlan "success" false "ok" false
    success.className `shouldEqual` "text-bg-success"
    success.role `shouldEqual` "status"
    success.autohide `shouldEqual` true
    let sticky = toastPlan "error" true "no" false
    sticky.className `shouldEqual` "text-bg-danger"
    sticky.ariaLive `shouldEqual` "assertive"
    sticky.autohide `shouldEqual` false

  it "leaves critical toasts unstyled, sticky, with their own template" do
    let critical = toastPlan "critical" false "boom" false
    critical.templateId `shouldEqual` "minsiCriticalToastTemplate"
    critical.className `shouldEqual` ""
    critical.autohide `shouldEqual` false

  it "waits longer to hide a toast with an action" do
    (toastPlan "success" false "x" true).delay `shouldEqual` 8000
    (toastPlan "success" false "x" false).delay `shouldEqual` 5000
