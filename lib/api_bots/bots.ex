defmodule ApiBots.Bots do
  use Ash.Domain,
    otp_app: :api_bots

  resources do
    resource ApiBots.Bots.BotConfiguration
    resource ApiBots.Bots.ExecutionLog
  end
end
