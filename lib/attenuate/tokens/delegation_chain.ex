defmodule Attenuate.Tokens.DelegationChain do
  @moduledoc """
  The recorded links of one chain, from the root to the leaf. Not `complete?`
  when the root was not reached, and then positions do not count from the root.
  """

  alias Attenuate.Tokens.DelegationNode

  @type t :: %__MODULE__{nodes: [DelegationNode.t()], complete?: boolean()}

  defstruct nodes: [], complete?: false
end
