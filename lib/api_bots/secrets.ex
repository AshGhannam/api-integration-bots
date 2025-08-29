defmodule ApiBots.Secrets do
  use AshAuthentication.Secret

  def secret_for(
        [:authentication, :tokens, :signing_secret],
        ApiBots.Accounts.User,
        _opts,
        _context
      ) do
    Application.fetch_env(:api_bots, :token_signing_secret)
  end
end
