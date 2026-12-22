defmodule Attenuate.Repo do
  use Ecto.Repo,
    otp_app: :attenuate,
    adapter: Ecto.Adapters.Postgres
end
