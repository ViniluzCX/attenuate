defmodule Attenuate.Vectors do
  @moduledoc "Reads the shared test vectors of `spec/vectors/`."

  @directory Path.expand("../../spec/vectors", __DIR__)

  def paths, do: Path.wildcard(Path.join(@directory, "{accepted,denied}-*.json"))

  def read!(path), do: path |> File.read!() |> Jason.decode!()

  def test_keys, do: read!(Path.join(@directory, "keys.json"))["test_keys"]

  def verify(vector) do
    request = %{
      with: vector["request"]["requested_resource"],
      can: vector["request"]["requested_action"],
      context: vector["request"]["request_context"]
    }

    Attenuate.Native.verify_chain(
      vector["token"],
      request,
      vector["trusted_root_issuers"],
      vector["revoked_jtis"],
      vector["verification_time"]
    )
  end
end
