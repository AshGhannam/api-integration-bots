defmodule ApiBots.Integrations do
  use Ash.Domain,
    otp_app: :api_bots

  resources do
    resource ApiBots.Integrations.Integration
    resource ApiBots.Integrations.Credential
  end
end
