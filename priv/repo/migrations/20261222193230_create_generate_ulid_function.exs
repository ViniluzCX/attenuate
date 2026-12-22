defmodule Attenuate.Repo.Migrations.CreateGenerateUlidFunction do
  use Ecto.Migration

  def change do
    # For gen_random_bytes.
    execute "CREATE EXTENSION IF NOT EXISTS pgcrypto", "DROP EXTENSION IF EXISTS pgcrypto"

    # A ULID stored as uuid: 48 bits of Unix milliseconds followed by 80 random
    # bits, so ids sort by the time of creation.
    execute """
            CREATE FUNCTION generate_ulid() RETURNS uuid
            LANGUAGE sql VOLATILE PARALLEL SAFE
            AS $$
              SELECT encode(
                substring(int8send(floor(extract(epoch FROM clock_timestamp()) * 1000)::bigint) FROM 3)
                  || gen_random_bytes(10),
                'hex'
              )::uuid
            $$
            """,
            "DROP FUNCTION generate_ulid()"
  end
end
