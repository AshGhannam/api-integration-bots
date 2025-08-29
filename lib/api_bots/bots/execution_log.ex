defmodule ApiBots.Bots.ExecutionLog do
  use Ash.Resource,
    otp_app: :api_bots,
    domain: ApiBots.Bots,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "execution_logs"
    repo ApiBots.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :status, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:pending, :running, :success, :failed, :retrying]]
    attribute :started_at, :utc_datetime_usec, public?: true
    attribute :completed_at, :utc_datetime_usec, public?: true
    attribute :result, :map, public?: true
    attribute :error_details, :map, public?: true
    timestamps()
  end

  relationships do
    belongs_to :bot_configuration, ApiBots.Bots.BotConfiguration, public?: true
  end

  actions do
    defaults [:create, :read, :update, :destroy]
  end
end
