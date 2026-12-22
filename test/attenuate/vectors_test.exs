defmodule Attenuate.VectorsTest do
  use ExUnit.Case, async: true

  alias Attenuate.Vectors

  test "every vector file is loaded" do
    assert length(Vectors.paths()) >= 44
  end

  for path <- Vectors.paths() do
    @path path
    test Path.basename(path, ".json") do
      vector = Vectors.read!(@path)

      actual =
        case Vectors.verify(vector) do
          {:accepted, _capability, _links} ->
            {"accepted", nil, nil}

          {:denied, denial_reason, index, _links} ->
            {"denied", Atom.to_string(denial_reason), index}
        end

      assert actual ==
               {vector["expected_authorization_result"], vector["expected_denial_reason"],
                vector["expected_failed_link_index"]}
    end
  end
end
