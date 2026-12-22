defmodule Attenuate.Tokens.DelegationChain do
  @moduledoc """
  The links of one chain, from the root to the leaf.

  `source` is `:recorded` for the links a decision recorded and `:rebuilt` for
  those found by walking up the observed links. `complete?` when the root is
  among them. `first_position` is the position of the first node counting from
  the root, or `nil` when it is not known.
  """

  alias Attenuate.Tokens.DelegationNode

  @type t :: %__MODULE__{
          nodes: [DelegationNode.t()],
          source: :recorded | :rebuilt,
          complete?: boolean(),
          first_position: 0 | 1 | nil
        }

  defstruct nodes: [], source: :rebuilt, complete?: false, first_position: nil
end
