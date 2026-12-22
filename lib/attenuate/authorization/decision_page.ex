defmodule Attenuate.Authorization.DecisionPage do
  @moduledoc "A page of decisions, newest first."

  alias Attenuate.Authorization.AuthorizationDecision

  @type t :: %__MODULE__{
          decisions: [AuthorizationDecision.t()],
          has_newer?: boolean(),
          has_older?: boolean()
        }

  defstruct decisions: [], has_newer?: false, has_older?: false
end
