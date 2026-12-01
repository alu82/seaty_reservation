defmodule SeatyReservationWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.

  At the first glance, this module may seem daunting, but its goal is
  to provide some core building blocks in your application, such as modals,
  tables, and forms. The components are mostly markup and well documented
  with doc strings and declarative assigns. You may customize and style
  them in any way you want, based on your application growth and needs.

  The default components use Tailwind CSS, a utility-first CSS framework.
  See the [Tailwind CSS documentation](https://tailwindcss.com) to learn
  how to customize them or feel free to swap in another framework altogether.

  Icons are provided by [heroicons](https://heroicons.com). See `icon/1` for usage.
  """
  use Phoenix.Component

  alias Phoenix.LiveView.JS
  use Gettext, backend: SeatyReservationWeb.Gettext

  @doc """
  Renders a modal.

  ## Examples

      <.modal id="confirm-modal">
        This is a modal.
      </.modal>

  JS commands may be passed to the `:on_cancel` to configure
  the closing/cancel event, for example:

      <.modal id="confirm" on_cancel={JS.navigate(~p"/posts")}>
        This is another modal.
      </.modal>

  """
  attr :id, :string, required: true
  attr :show, :boolean, default: false
  attr :on_cancel, JS, default: %JS{}
  slot :inner_block, required: true

  def modal(assigns) do
    ~H"""
    <div
      id={@id}
      phx-mounted={@show && show_modal(@id)}
      phx-remove={hide_modal(@id)}
      data-cancel={JS.exec(@on_cancel, "phx-remove")}
      class="relative z-50 hidden"
    >
      <div id={"#{@id}-bg"} class="bg-surface-muted/90 fixed inset-0 transition-opacity" aria-hidden="true" />
      <div
        class="fixed inset-0 overflow-y-auto"
        aria-labelledby={"#{@id}-title"}
        aria-describedby={"#{@id}-description"}
        role="dialog"
        aria-modal="true"
        tabindex="0"
      >
        <div class="flex min-h-full items-center justify-center">
          <div class="w-full max-w-3xl p-4 sm:p-6 lg:py-8">
            <.focus_wrap
              id={"#{@id}-container"}
              phx-window-keydown={JS.exec("data-cancel", to: "##{@id}")}
              phx-key="escape"
              phx-click-away={JS.exec("data-cancel", to: "##{@id}")}
              class="relative hidden rounded-lg bg-surface p-6 shadow-lg ring-1 ring-border transition sm:p-8"
            >
              <div class="absolute top-6 right-5">
                <.button
                  phx-click={JS.exec("data-cancel", to: "##{@id}")}
                  type="button"
                  variant={:tertiary}
                  size={:icon}
                  aria-label={gettext("close")}
                  title={gettext("close")}
                >
                  <.icon name="hero-x-mark-solid" class="h-5 w-5" />
                </.button>
              </div>
              <div id={"#{@id}-content"}>
                <%= render_slot(@inner_block) %>
              </div>
            </.focus_wrap>
          </div>
        </div>
      </div>
    </div>
    """
  end

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash kind={:info} phx-mounted={show("#flash")}>Welcome Back!</.flash>
  """
  attr :id, :string, default: "flash", doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :warning, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      role="alert"
      class={[
        "fixed inset-x-2 top-2 z-50 rounded-lg p-3 pr-14 ring-1 sm:left-auto sm:w-96 [overflow-wrap:anywhere]",
        @kind == :info && "bg-success-surface text-success ring-success",
        @kind == :warning && "bg-warning-surface text-warning ring-warning",
        @kind == :error && "bg-danger-surface text-danger shadow-md ring-danger"
      ]}
      {@rest}
    >
      <p :if={@title} class="flex items-center gap-1.5 text-sm font-semibold leading-6">
        <.icon :if={@kind == :info} name="hero-information-circle-mini" class="h-4 w-4" />
        <.icon :if={@kind in [:warning, :error]} name="hero-exclamation-circle-mini" class="h-4 w-4" />
        <%= @title %>
      </p>
      <p class="mt-2 text-sm leading-5"><%= msg %></p>
      <.button
        type="button"
        variant={:tertiary}
        size={:icon}
        class="absolute top-1 right-1"
        phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> JS.hide(to: "##{@id}")}
        aria-label={gettext("Close message")}
        title={gettext("Close message")}
      >
        <.icon name="hero-x-mark-solid" class="h-5 w-5" />
      </.button>
    </div>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  def flash_group(assigns) do
    ~H"""
    <.flash id="flash-info" kind={:info} title={gettext("Success")} flash={@flash} />
    <.flash id="flash-warning" kind={:warning} title="Partial allocation" flash={@flash} />
    <.flash id="flash-error" kind={:error} title={gettext("Error")} flash={@flash} />
    <.flash
      id="client-error"
      kind={:error}
      title={gettext("Connection lost")}
      phx-disconnected={show(".phx-client-error #client-error")}
      phx-connected={hide("#client-error")}
      hidden
    >
      <%= gettext("Attempting to reconnect") %>
      <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 motion-safe:animate-spin" />
    </.flash>

    <.flash
      id="server-error"
      kind={:error}
      title={gettext("Something went wrong")}
      phx-disconnected={show(".phx-server-error #server-error")}
      phx-connected={hide("#server-error")}
      hidden
    >
      <%= gettext("Attempting to reconnect") %>
      <.icon name="hero-arrow-path" class="ml-1 h-3 w-3 motion-safe:animate-spin" />
    </.flash>
    """
  end

  @doc """
  Renders a simple form.

  ## Examples

      <.simple_form for={@form} phx-change="validate" phx-submit="save">
        <.input field={@form[:email]} label="Email"/>
        <.input field={@form[:username]} label="Username" />
        <:actions>
          <.button>Save</.button>
        </:actions>
      </.simple_form>
  """
  attr :for, :any, required: true, doc: "the datastructure for the form"
  attr :as, :any, default: nil, doc: "the server side parameter to collect all input under"
  attr :compact, :boolean, default: false, doc: "use tighter spacing within an administrative page"

  attr :rest, :global,
    include: ~w(autocomplete name rel action enctype method novalidate target multipart),
    doc: "the arbitrary HTML attributes to apply to the form tag"

  slot :inner_block, required: true
  slot :actions, doc: "the slot for form actions, such as a submit button"

  def simple_form(assigns) do
    ~H"""
    <.form :let={f} for={@for} as={@as} {@rest}>
      <div class={[if(@compact, do: "space-y-4", else: "mt-10 space-y-8"), "bg-surface"]}>
        <%= render_slot(@inner_block, f) %>
        <div :for={action <- @actions} class="mt-2 flex items-center justify-between gap-6">
          <%= render_slot(action, f) %>
        </div>
      </div>
    </.form>
    """
  end

  @doc """
  Renders a button. Use `:action` and `:method` for standalone HTTP actions
  handled by Phoenix HTML, including actions with a `data-confirm` prompt.

  ## Examples

      <.button>Send!</.button>
      <.button type="button" variant={:tertiary} phx-click="expand">Expand all</.button>
      <.button action="/posts/42" method={:delete} variant={:destructive}
        data-confirm="Delete this post?">Delete</.button>
  """
  attr :type, :string, default: nil
  attr :class, :string, default: nil
  attr :variant, :atom,
    values: [:primary, :secondary, :tertiary, :destructive, :destructive_solid, :filter],
    default: :primary

  attr :size, :atom, values: [:default, :compact, :icon], default: :default
  attr :action, :string, default: nil
  attr :method, :atom, values: [:post, :patch, :put, :delete], default: :post
  attr :rest, :global, include: ~w(disabled form name value onclick popovertarget)

  slot :inner_block, required: true

  def button(assigns) do
    assigns = assign(assigns, :classes, [button_classes(assigns.variant, assigns.size), assigns.class])

    ~H"""
    <%= if @action do %>
      <%= Phoenix.HTML.Link.button(
        render_slot(@inner_block),
        [to: @action, method: @method, type: "button", class: @classes] ++ Enum.to_list(@rest)
      ) %>
    <% else %>
      <button type={@type} class={@classes} {@rest}>
        <%= render_slot(@inner_block) %>
      </button>
    <% end %>
    """
  end

  @doc "Returns button styling for native controls and Phoenix links."
  def button_classes(variant, size \\ :default) do
    [
      "inline-flex cursor-pointer items-center justify-center gap-1.5 rounded-md border text-sm font-medium",
      "motion-safe:transition-colors [@media(pointer:coarse)]:min-h-control-touch",
      "disabled:cursor-not-allowed disabled:border-transparent disabled:bg-surface-muted disabled:text-text-muted",
      "phx-click-loading:cursor-wait phx-click-loading:opacity-70",
      "phx-submit-loading:cursor-wait phx-submit-loading:opacity-70 phx-submit-loading:disabled:cursor-wait",
      button_size(size),
      button_variant(variant)
    ]
  end

  defp button_size(:default), do: "min-h-control px-3 py-1.5"
  defp button_size(:compact), do: "min-h-control-compact px-2 py-1"
  defp button_size(:icon), do: "min-h-control-compact w-8 shrink-0 [@media(pointer:coarse)]:w-11"

  defp button_variant(:primary),
    do: "border-transparent bg-primary text-surface [&:not(:disabled)]:hover:bg-primary-hover [&:not(:disabled)]:active:shadow-inner"

  defp button_variant(:secondary),
    do: "border-border-strong bg-surface text-primary [&:not(:disabled)]:hover:bg-surface-hover [&:not(:disabled)]:active:bg-selected"

  defp button_variant(:tertiary),
    do: "border-transparent text-text-secondary [&:not(:disabled)]:hover:bg-surface-hover [&:not(:disabled)]:hover:text-interactive-hover [&:not(:disabled)]:active:bg-selected"

  defp button_variant(:destructive),
    do: "border-transparent text-danger [&:not(:disabled)]:hover:bg-danger-surface [&:not(:disabled)]:active:shadow-inner"

  defp button_variant(:destructive_solid),
    do: "border-transparent bg-danger text-surface [&:not(:disabled)]:hover:bg-danger/90 [&:not(:disabled)]:active:shadow-inner"

  defp button_variant(:filter) do
    [
      "border-border-strong bg-surface text-text-secondary [&:not(:disabled)]:hover:bg-surface-hover [&:not(:disabled)]:active:bg-selected",
      "aria-pressed:border-interactive aria-pressed:bg-selected aria-pressed:text-interactive aria-pressed:underline",
      "aria-[current=page]:border-interactive aria-[current=page]:bg-selected aria-[current=page]:text-interactive aria-[current=page]:underline",
      "underline-offset-2"
    ]
  end

  @doc "Returns semantic styles for Phoenix links."
  def link_classes(:entity),
    do: "rounded-sm text-sm font-medium text-interactive underline underline-offset-2 hover:text-interactive-hover active:text-primary"

  def link_classes(:inline),
    do: "rounded-sm text-interactive underline underline-offset-2 hover:text-interactive-hover active:text-primary"

  def link_classes(:navigation) do
    [
      "rounded-sm text-text-secondary underline-offset-4 hover:text-interactive-hover hover:underline active:text-primary",
      "aria-[current=page]:font-semibold aria-[current=page]:text-interactive aria-[current=page]:underline",
      "aria-[current=location]:font-semibold aria-[current=location]:text-interactive aria-[current=location]:underline"
    ]
  end

  @doc "Renders a compact entity link for metadata and associated records."
  attr :href, :string, required: true
  slot :inner_block, required: true

  def entity_tag_link(assigns) do
    ~H"""
    <.link
      href={@href}
      class={[
        "inline-flex max-w-full cursor-pointer items-center justify-center rounded border border-interactive/40 bg-transparent px-2 py-0.5",
        "text-compact font-medium text-interactive no-underline [overflow-wrap:anywhere]",
        "hover:border-interactive hover:bg-selected active:border-interactive-hover active:bg-selected",
        "focus-visible:border-interactive focus-visible:bg-selected",
        "[@media(pointer:coarse)]:min-h-control-compact [@media(pointer:coarse)]:min-w-11"
      ]}
    >
      <%= render_slot(@inner_block) %>
    </.link>
    """
  end

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information.

  ## Examples

      <.input field={@form[:email]} type="email" />
      <.input name="my-input" errors={["oh no!"]} />
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file hidden month number password
               range radio search select tel text textarea time url week)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  slot :inner_block

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(field.errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(assigns) do
    error_id = if assigns.id && assigns.errors != [], do: "#{assigns.id}-errors"
    rest = assigns.rest

    rest =
      if error_id do
        descriptions = [rest[:"aria-describedby"], error_id] |> Enum.reject(&is_nil/1)
        Map.merge(rest, %{"aria-describedby": Enum.join(descriptions, " "), "aria-invalid": "true"})
      else
        rest
      end

    assigns
    |> assign(error_id: error_id, rest: rest)
    |> render_input()
  end

  defp render_input(%{type: "checkbox", value: value} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn -> Phoenix.HTML.Form.normalize_value("checkbox", value) end)

    ~H"""
    <div phx-feedback-for={@name}>
      <label class="flex items-center gap-4 text-sm leading-6 text-text-secondary [@media(pointer:coarse)]:min-h-control-touch">
        <input type="hidden" name={@name} value="false" />
        <input
          type="checkbox"
          id={@id}
          name={@name}
          value="true"
          checked={@checked}
          class={checkbox_classes()}
          {@rest}
        />
        <%= @label %>
      </label>
      <.input_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp render_input(%{type: "select"} = assigns) do
    ~H"""
    <div phx-feedback-for={@name}>
      <.label for={@id}><%= @label %></.label>
      <select
        id={@id}
        name={@name}
        class={[
          "mt-2 block min-h-control w-full rounded-md bg-surface py-1.5 text-text sm:text-sm [@media(pointer:coarse)]:min-h-control-touch",
          "focus:ring-0 focus-visible:outline-interactive disabled:cursor-not-allowed disabled:bg-surface-muted",
          "phx-no-feedback:border-border-strong phx-no-feedback:focus:border-interactive",
          @errors == [] && "border-border-strong focus:border-interactive",
          @errors != [] && "border-danger focus:border-danger"
        ]}
        multiple={@multiple}
        {@rest}
      >
        <option :if={@prompt} value=""><%= @prompt %></option>
        <%= Phoenix.HTML.Form.options_for_select(@options, @value) %>
      </select>
      <.input_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp render_input(%{type: "textarea"} = assigns) do
    ~H"""
    <div phx-feedback-for={@name}>
      <.label for={@id}><%= @label %></.label>
      <textarea
        id={@id}
        name={@name}
        class={[
          "mt-2 block min-h-[6rem] w-full rounded-md bg-surface text-text placeholder:text-text-muted sm:text-sm",
          "focus:ring-0 focus-visible:outline-interactive disabled:cursor-not-allowed disabled:bg-surface-muted",
          "phx-no-feedback:border-border-strong phx-no-feedback:focus:border-interactive",
          @errors == [] && "border-border-strong focus:border-interactive",
          @errors != [] && "border-danger focus:border-danger"
        ]}
        {@rest}
      ><%= Phoenix.HTML.Form.normalize_value("textarea", @value) %></textarea>
      <.input_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  defp render_input(assigns) do
    ~H"""
    <div phx-feedback-for={@name}>
      <.label for={@id}><%= @label %></.label>
      <input
        type={@type}
        name={@name}
        id={@id}
        value={Phoenix.HTML.Form.normalize_value(@type, @value)}
        class={[
          "mt-2 block min-h-control w-full rounded-md bg-surface py-1.5 text-text placeholder:text-text-muted sm:text-sm [@media(pointer:coarse)]:min-h-control-touch",
          "focus:ring-0 focus-visible:outline-interactive disabled:cursor-not-allowed disabled:bg-surface-muted",
          "phx-no-feedback:border-border-strong phx-no-feedback:focus:border-interactive",
          @errors == [] && "border-border-strong focus:border-interactive",
          @errors != [] && "border-danger focus:border-danger"
        ]}
        {@rest}
      />
      <.input_errors id={@error_id} errors={@errors} />
    </div>
    """
  end

  defp input_errors(assigns) do
    ~H"""
    <div :if={@errors != []} id={@id}>
      <.error :for={msg <- @errors}><%= msg %></.error>
    </div>
    """
  end

  @doc "Returns the shared checkbox styles for custom form fields."
  def checkbox_classes do
    "cursor-pointer rounded border-border-strong text-interactive focus:ring-0 focus-visible:outline-interactive enabled:hover:border-interactive disabled:cursor-not-allowed disabled:bg-surface-muted"
  end

  @doc """
  Renders a label.
  """
  attr :for, :string, default: nil
  slot :inner_block, required: true

  def label(assigns) do
    ~H"""
    <label for={@for} class="block text-sm font-medium leading-6 text-text">
      <%= render_slot(@inner_block) %>
    </label>
    """
  end

  @doc """
  Generates a generic error message.
  """
  slot :inner_block, required: true

  def error(assigns) do
    ~H"""
    <p class="mt-3 flex items-start gap-3 text-sm leading-6 text-danger phx-no-feedback:hidden">
      <.icon name="hero-exclamation-circle-mini" class="mt-1 h-4 w-4 flex-none" />
      <%= render_slot(@inner_block) %>
    </p>
    """
  end

  @doc "Renders a page title, optional description, and page actions."
  attr :compact, :boolean, default: false
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def page_header(assigns) do
    ~H"""
    <header class={[
      "flex",
      if(@compact,
        do: "mb-4 flex-wrap items-center justify-between gap-x-3 gap-y-2",
        else: "mb-8 flex-col gap-3 sm:flex-row sm:items-start sm:justify-between"
      )
    ]}>
      <div class="min-w-0">
        <h1 class="break-words text-2xl font-semibold text-text"><%= render_slot(@inner_block) %></h1>
        <p :if={@subtitle != []} class="mt-1 text-sm text-text-secondary"><%= render_slot(@subtitle) %></p>
      </div>
      <div :if={@actions != []} class="flex flex-wrap gap-2 sm:justify-end"><%= render_slot(@actions) %></div>
    </header>
    """
  end

  @doc "Renders an administrative section title and optional secondary actions."
  attr :id, :string, default: nil, doc: "id of the heading for use with aria-labelledby"
  slot :inner_block, required: true
  slot :actions

  def section_header(assigns) do
    ~H"""
    <header class="mb-4 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
      <h2 id={@id} class="min-w-0 break-words text-lg font-semibold text-text"><%= render_slot(@inner_block) %></h2>
      <div :if={@actions != []} class="flex flex-wrap gap-2 sm:justify-end"><%= render_slot(@actions) %></div>
    </header>
    """
  end

  @doc "Renders a horizontally scrollable set of links for selecting a parent resource."
  attr :label, :string, required: true

  slot :item, required: true do
    attr :href, :string, required: true
    attr :current, :boolean, required: true
    attr :subtitle, :string
  end

  def resource_tabs(assigns) do
    ~H"""
    <nav
      aria-label={@label}
      data-resource-tabs
      class="mb-4 flex gap-2 overflow-x-auto border-b border-border pb-1"
    >
      <.link
        :for={item <- @item}
        href={item.href}
        aria-current={if item.current, do: "page"}
        class={[
          "flex min-h-control-touch max-w-full shrink-0 flex-col justify-center break-words border-b-2 border-transparent px-3 py-2 text-sm text-text-secondary",
          "hover:bg-surface-hover hover:text-interactive-hover focus-visible:-outline-offset-2",
          "aria-[current=page]:border-interactive aria-[current=page]:font-semibold aria-[current=page]:text-interactive"
        ]}
      >
        <span><%= render_slot(item) %></span>
        <span :if={item[:subtitle]} class="text-xs font-normal text-text-secondary">
          <%= item.subtitle %>
        </span>
      </.link>
    </nav>
    """
  end

  @doc "Renders a labelled search field with an integrated desktop submit button and clear link."
  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :value, :string, default: ""
  attr :clear_href, :string, required: true

  def search_input(assigns) do
    ~H"""
    <div class="relative min-w-0 flex-1">
      <label for={@id} class="sr-only"><%= @label %></label>
      <input
        id={@id}
        name={@name}
        type="search"
        value={@value}
        placeholder={@label}
        class={[
          "min-h-control w-full rounded-md border-border-strong bg-surface px-3 py-1.5 text-text placeholder:text-text-muted",
          "focus:border-interactive focus:ring-0 focus-visible:outline-interactive sm:text-sm [@media(pointer:coarse)]:min-h-control-touch",
          "sm:[&::-webkit-search-cancel-button]:hidden",
          if(@value == "", do: "sm:pr-12", else: "sm:pr-24")
        ]}
      />
      <.link
        :if={@value != ""}
        href={@clear_href}
        class={[button_classes(:tertiary, :icon), "absolute right-12 top-1/2 -translate-y-1/2 focus-visible:-outline-offset-2 max-sm:hidden"]}
        aria-label="Clear search"
        title="Clear search"
      >
        <.icon name="hero-x-mark" class="h-5 w-5" />
      </.link>
      <.button
        type="submit"
        variant={:tertiary}
        size={:icon}
        class="absolute right-0.5 top-1/2 -translate-y-1/2 focus-visible:-outline-offset-2 max-sm:hidden"
        aria-label={@label}
        title={@label}
      >
        <.icon name="hero-magnifying-glass" class="h-5 w-5" />
      </.button>
    </div>
    """
  end

  @doc "Lays out listing search, filters, utilities, and a result count."
  attr :result_id, :string, default: nil

  slot :search_toggle
  slot :search
  slot :inner_block
  slot :results

  def listing_toolbar(assigns) do
    ~H"""
    <div class="flex flex-wrap items-center gap-x-1 gap-y-2 sm:gap-x-2">
      <%= render_slot(@search_toggle) %>
      <%= render_slot(@search) %>
      <%= render_slot(@inner_block) %>
      <p :if={@results != []} id={@result_id} class="ml-auto text-compact tabular-nums text-text-secondary">
        <%= render_slot(@results) %>
      </p>
    </div>
    """
  end

  attr :table_id, :string, required: true
  attr :label, :string, required: true

  def table_details_controls(assigns) do
    ~H"""
    <div role="group" aria-label={@label} class="flex gap-1">
      <.button
        :for={{state, label, icon} <- [
          {"open", "Expand all", "hero-chevron-double-down"},
          {"closed", "Collapse all", "hero-chevron-double-up"}
        ]}
        type="button"
        variant={:tertiary}
        size={:icon}
        aria-controls={@table_id}
        aria-label={label}
        title={label}
        data-table-details={state}
      >
        <.icon name={icon} class="h-4 w-4" />
      </.button>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :label, :string, required: true

  slot :item, required: true do
    attr :label, :string, required: true
    attr :icon, :string, required: true
    attr :href, :string
    attr :action, :string
    attr :method, :atom
    attr :confirm, :string
    attr :destructive, :boolean
  end

  def row_actions(assigns) do
    {destructive, regular} = Enum.split_with(assigns.item, & &1[:destructive])
    assigns = assign(assigns, regular: regular, destructive: destructive)

    ~H"""
    <.button
      :if={@item != []}
      id={"#{@id}-trigger"}
      type="button"
      variant={:tertiary}
      size={:icon}
      class="aria-expanded:bg-selected"
      popovertarget={@id}
      aria-controls={"#{@id}-items"}
      aria-haspopup="menu"
      aria-expanded="false"
      aria-label={"More actions for #{@label}"}
      title={"More actions for #{@label}"}
      data-row-actions-trigger
    >
      <.icon name="hero-ellipsis-horizontal" class="h-5 w-5" />
    </.button>
    <div
      :if={@item != []}
      id={@id}
      popover="auto"
      data-row-actions
      class="invisible fixed inset-auto m-0 w-max min-w-48 max-w-[calc(100vw-1rem)] overflow-y-auto overscroll-contain rounded-lg border border-border bg-surface p-1 text-left whitespace-normal shadow-sm data-[positioned]:visible"
    >
      <div id={"#{@id}-heading"} class="border-b border-border px-2 py-2 text-compact font-medium text-text-secondary [overflow-wrap:anywhere]">
        <%= @label %>
      </div>
      <div id={"#{@id}-items"} role="menu" aria-labelledby={"#{@id}-heading"} class="flex flex-col py-1">
        <.row_action_item :for={item <- @regular} item={item} />
        <div :if={@regular != [] && @destructive != []} role="separator" class="my-1 border-t border-border"></div>
        <.row_action_item :for={item <- @destructive} item={item} />
      </div>
    </div>
    """
  end

  defp row_action_item(assigns) do
    variant = if assigns.item[:destructive], do: :destructive, else: :tertiary
    assigns = assign(assigns, variant: variant)

    ~H"""
    <.link
      :if={@item[:href]}
      href={@item.href}
      role="menuitem"
      tabindex="-1"
      class={[button_classes(@variant, :compact), "w-full !justify-start -outline-offset-2"]}
    >
      <.icon name={@item.icon} class="h-4 w-4 shrink-0" />
      <%= @item.label %>
    </.link>
    <.button
      :if={@item[:action]}
      action={@item.action}
      method={@item[:method] || :post}
      variant={@variant}
      size={:compact}
      role="menuitem"
      tabindex="-1"
      class="w-full !justify-start text-left -outline-offset-2"
      data-confirm={@item[:confirm]}
    >
      <.icon name={@item.icon} class="h-4 w-4 shrink-0" />
      <%= @item.label %>
    </.button>
    """
  end

  attr :action, :string, required: true
  attr :label, :string, required: true
  attr :confirm, :string, required: true
  slot :inner_block, required: true

  def delete_section(assigns) do
    ~H"""
    <details class="group mt-8 rounded-lg border border-border bg-danger-surface p-6">
      <summary
        id="danger-zone-toggle"
        class={[button_classes(:tertiary), "w-full !justify-between list-none [&::-webkit-details-marker]:hidden"]}
        aria-controls="danger-zone-content"
      >
        <span class="inline-flex items-center gap-2 text-lg font-semibold text-danger">
          <.icon name="hero-exclamation-triangle" class="h-5 w-5" />
          Danger zone
        </span>
        <.icon name="hero-chevron-down" class="h-5 w-5 text-danger group-open:rotate-180" />
      </summary>
      <div id="danger-zone-content" class="mt-4">
        <p class="mb-4 text-sm text-danger"><%= render_slot(@inner_block) %></p>
        <.button action={@action} method={:delete} variant={:destructive_solid} data-confirm={@confirm}>
          <%= @label %>
        </.button>
      </div>
    </details>
    """
  end

  slot :inner_block, required: true

  def empty_state(assigns) do
    ~H"""
    <p class="rounded-lg border border-border bg-surface-muted px-4 py-3 text-sm text-text-secondary">
      <%= render_slot(@inner_block) %>
    </p>
    """
  end

  @doc """
  Renders an administrative listing. Pass `:details` with `:row_id` and
  `:expand_label` to place a disclosure and a detail row in each row group.
  """
  attr :id, :string, required: true
  attr :label, :string, default: nil, doc: "accessible name for the scrollable region"
  attr :class, :string, default: nil
  attr :rows, :list, required: true
  attr :row_id, :any, default: nil, doc: "the function for generating the row id"
  attr :scroll, :boolean, default: false, doc: "allow the table to shrink to its intrinsic minimum width"
  attr :reflow, :boolean, default: false, doc: "retain explicit table roles when CSS changes the display layout"
  attr :row_click, :any, default: nil, doc: "the function for handling phx-click on each row"
  attr :expand_label, :any, default: nil, doc: "the function for naming the disclosure for each mapped row"

  attr :row_item, :any,
    default: &Function.identity/1,
    doc: "the function for mapping each row before rendering its slots"

  slot :col, required: true do
    attr :label, :string
    attr :numeric, :boolean
    attr :class, :string
  end

  slot :action, doc: "the slot for showing user actions in the last table column"
  slot :details, doc: "content for the detail row below the summary"
  slot :empty, doc: "the message shown for an empty list"

  def table(assigns) do
    stream? = match?(%Phoenix.LiveView.LiveStream{}, assigns.rows)

    assigns =
      assign(assigns,
        stream?: stream?,
        row_id: assigns.row_id || if(stream?, do: fn {id, _item} -> id end),
        expandable?: assigns.details != [],
        colspan: length(assigns.col) + if(assigns.action == [], do: 1, else: 2)
      )

    ~H"""
    <div class={@class}>
      <%= if @rows == [] && @empty != [] do %>
        <.empty_state><%= render_slot(@empty) %></.empty_state>
      <% else %>
        <div
          class="overflow-x-auto [container-type:inline-size] focus-visible:-outline-offset-2"
          data-listing-table
          role={@label && "region"}
          aria-label={@label}
          tabindex={@label && "0"}
        >
          <table
            id={@expandable? && @id}
            phx-update={@expandable? && @stream? && "stream"}
            role={@reflow && "table"}
            class={["w-full text-sm text-text", !@scroll && "min-w-[30rem]"]}
          >
            <thead id={"#{@id}-head"} role={@reflow && "rowgroup"} class="bg-surface-muted text-left text-compact text-text-secondary">
              <tr role={@reflow && "row"} class="border-b border-border">
                <th :if={@expandable?} role={@reflow && "columnheader"} scope="col" class="w-px px-2 py-2 sm:px-3">
                  <span class="sr-only">Details</span>
                </th>
                <th
                  :for={col <- @col}
                  role={@reflow && "columnheader"}
                  scope="col"
                  class={["px-2 py-2 font-medium sm:px-3", col[:numeric] && "text-right", col[:class]]}
                >
                  <%= col[:label] %>
                </th>
                <th :if={@action != []} role={@reflow && "columnheader"} scope="col" class="w-px px-2 py-2 text-right font-medium sm:px-3">
                  Actions
                </th>
              </tr>
            </thead>
            <%= if @expandable? do %>
              <tbody :for={row <- @rows} id={@row_id.(row)} role={@reflow && "rowgroup"}>
                <% item = @row_item.(row) %>
                <.table_row
                  id={"#{@row_id.(row)}-summary"}
                  item={item}
                  col={@col}
                  action={@action}
                  details_id={"#{@row_id.(row)}-details"}
                  expand_label={@expand_label.(item)}
                  reflow={@reflow}
                />
                <tr id={"#{@row_id.(row)}-details"} role={@reflow && "row"} hidden class="border-b border-border bg-surface-muted">
                  <td role={@reflow && "cell"} colspan={@colspan} class="p-0">
                    <div class="sticky left-0 max-w-[100cqw] px-3 py-4 sm:px-4">
                      <%= render_slot(@details, item) %>
                    </div>
                  </td>
                </tr>
              </tbody>
            <% else %>
              <tbody id={@id} role={@reflow && "rowgroup"} phx-update={@stream? && "stream"}>
                <.table_row
                  :for={row <- @rows}
                  id={@row_id && @row_id.(row)}
                  item={@row_item.(row)}
                  click={@row_click && @row_click.(row)}
                  col={@col}
                  action={@action}
                  reflow={@reflow}
                />
              </tbody>
            <% end %>
          </table>
        </div>
      <% end %>
    </div>
    """
  end

  defp table_row(assigns) do
    assigns = assign_new(assigns, :click, fn -> nil end)
    assigns = assign_new(assigns, :details_id, fn -> nil end)
    assigns = assign_new(assigns, :expand_label, fn -> nil end)

    ~H"""
    <tr
      id={@id}
      role={@reflow && "row"}
      data-table-summary={@reflow && not is_nil(@details_id)}
      class={[
        "border-b border-border hover:bg-surface-hover",
        @details_id && "[&:has([data-table-expand][aria-expanded=true])]:bg-selected"
      ]}
    >
      <td :if={@details_id} role={@reflow && "cell"} data-table-disclosure={@reflow} class="px-2 sm:px-3">
        <.button
          type="button"
          variant={:tertiary}
          size={:icon}
          class="group"
          data-table-expand
          aria-expanded="false"
          aria-controls={@details_id}
          aria-label={@expand_label}
          title={@expand_label}
        >
          <.icon name="hero-chevron-right-mini" class="h-5 w-5 group-aria-expanded:rotate-90" />
        </.button>
      </td>
      <td
        :for={col <- @col}
        role={@reflow && "cell"}
        phx-click={@click}
        class={[
          "px-2 sm:px-3",
          col[:numeric] && "whitespace-nowrap text-right tabular-nums",
          @click && "cursor-pointer",
          col[:class]
        ]}
      >
        <div class={["flex min-h-table-row items-center py-1", col[:numeric] && "justify-end"]}>
          <div class="min-w-0"><%= render_slot(col, @item) %></div>
        </div>
      </td>
      <td :if={@action != []} role={@reflow && "cell"} data-table-actions={@reflow} class="px-2 text-right sm:px-3">
        <div class="flex min-h-table-row items-start justify-end gap-1 whitespace-nowrap py-2">
          <%= render_slot(@action, @item) %>
        </div>
      </td>
    </tr>
    """
  end

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title"><%= @post.title %></:item>
        <:item title="Views"><%= @post.views %></:item>
      </.list>
  """
  attr :compact, :boolean, default: false, doc: "use tighter spacing within an administrative page"

  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <div class={unless(@compact, do: "mt-14")}>
      <dl class="divide-y divide-border">
        <div :for={item <- @item} class={["flex flex-col gap-1 text-sm leading-6 sm:flex-row sm:gap-8", if(@compact, do: "py-2 first:pt-0 last:pb-0", else: "py-4")]}>
          <dt class="break-words text-text-secondary sm:w-1/4 sm:flex-none"><%= item.title %></dt>
          <dd class="min-w-0 text-text [overflow-wrap:anywhere]"><%= render_slot(item) %></dd>
        </div>
      </dl>
    </div>
    """
  end

  @doc """
  Renders a back navigation link.

  ## Examples

      <.back navigate={~p"/posts"}>Back to posts</.back>
  """
  attr :navigate, :any, required: true
  slot :inner_block, required: true

  def back(assigns) do
    ~H"""
    <div class="mt-8">
      <.link
        navigate={@navigate}
        class={button_classes(:tertiary)}
      >
        <.icon name="hero-arrow-left-mini" class="h-4 w-4" />
        <%= render_slot(@inner_block) %>
      </.link>
    </div>
    """
  end

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from your `assets/vendor/heroicons` directory and bundled
  within your compiled app.css by the plugin in your `assets/tailwind.config.js`.

  ## Examples

      <.icon name="hero-x-mark-solid" />
      <.icon name="hero-arrow-path" class="ml-1 w-3 h-3 animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :string, default: nil

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} aria-hidden="true" />
    """
  end

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      transition:
        {"transition-all transform ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all transform ease-in duration-200",
         "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  def show_modal(js \\ %JS{}, id) when is_binary(id) do
    js
    |> JS.show(to: "##{id}")
    |> JS.show(
      to: "##{id}-bg",
      transition: {"transition-all transform ease-out duration-300", "opacity-0", "opacity-100"}
    )
    |> show("##{id}-container")
    |> JS.add_class("overflow-hidden", to: "body")
    |> JS.focus_first(to: "##{id}-content")
  end

  def hide_modal(js \\ %JS{}, id) do
    js
    |> JS.hide(
      to: "##{id}-bg",
      transition: {"transition-all transform ease-in duration-200", "opacity-100", "opacity-0"}
    )
    |> hide("##{id}-container")
    |> JS.hide(to: "##{id}", transition: {"block", "block", "hidden"})
    |> JS.remove_class("overflow-hidden", to: "body")
    |> JS.pop_focus()
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(SeatyReservationWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(SeatyReservationWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Renders a FAQ section with collapsible questions and answers.

  ## Examples

      <.faq>
        <:item question="How do I make a reservation?">
          You can make a reservation using our online form above.
        </:item>
        <:item question="When will I receive confirmation?">
          You will receive a confirmation email within 24 hours.
        </:item>
      </.faq>
  """
  slot :item, required: true do
    attr :question, :string, required: true
  end

  def faq(assigns) do
    ~H"""
    <section class="mt-8 border-t border-border pt-8" aria-labelledby="faq-heading">
      <.section_header id="faq-heading"><%= gettext("Häufig gestellte Fragen") %></.section_header>
      <div class="space-y-2">
        <details :for={item <- @item} class="group rounded-lg border border-border">
          <summary class={[button_classes(:tertiary), "w-full !justify-between list-none text-left [&::-webkit-details-marker]:hidden"]}>
            <span><%= item.question %></span>
            <.icon
              name="hero-chevron-down-solid"
              class="h-4 w-4 shrink-0 group-open:rotate-180"
            />
          </summary>
          <div class="px-3 pt-2 pb-3 text-sm leading-relaxed text-text-secondary">
            <%= render_slot(item) %>
          </div>
        </details>
      </div>
    </section>
    """
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end
end
