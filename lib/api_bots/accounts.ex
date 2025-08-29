defmodule ApiBots.Accounts do
  use Ash.Domain, otp_app: :api_bots, extensions: [AshAdmin.Domain]

  admin do
    show? true
  end

  resources do
    resource ApiBots.Accounts.Token
    resource ApiBots.Accounts.User
  end
end
