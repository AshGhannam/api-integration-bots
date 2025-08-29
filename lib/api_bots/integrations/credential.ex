defmodule ApiBots.Integrations.Credential do
  use Ash.Resource,
    otp_app: :api_bots,
    domain: ApiBots.Integrations,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "credentials"
    repo ApiBots.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, allow_nil?: false, public?: true
    # For now storing as map - can add encryption later with AshCloak if needed
    attribute :credentials, :map, allow_nil?: false, sensitive?: true
    timestamps()
  end

  relationships do
    belongs_to :integration, ApiBots.Integrations.Integration, public?: true
  end

  actions do
    defaults [:read, :update, :destroy]
    
    create :create do
      accept [:name, :credentials, :integration_id]
      primary? true
    end
  end
end
