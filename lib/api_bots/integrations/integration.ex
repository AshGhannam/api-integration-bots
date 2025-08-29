defmodule ApiBots.Integrations.Integration do
  use Ash.Resource,
    otp_app: :api_bots,
    domain: ApiBots.Integrations,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "integrations"
    repo ApiBots.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, allow_nil?: false, public?: true
    attribute :base_url, :string, allow_nil?: false, public?: true
    attribute :auth_strategy, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:api_key_header, :bearer_token, :oauth2]]
    attribute :rate_limit_info, :map, public?: true
    timestamps()
  end

  actions do
    defaults [:read, :update, :destroy]
    
    create :create do
      accept [:name, :base_url, :auth_strategy, :rate_limit_info]
      primary? true
    end
  end
end
