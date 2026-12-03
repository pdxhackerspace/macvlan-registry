module ApplicationHelper
  # An address with a button that copies it. The button stays hidden until
  # app/assets/javascripts/copy.js finds it can copy.
  def copyable(value)
    tag.span(class: 'copyable') do
      tag.span(value, class: 'mono copyable-value') +
        tag.button('Copy', type: 'button', class: 'copy', hidden: true,
                           data: { copy: value }, aria: { label: "Copy #{value}", live: 'polite' })
    end
  end
end
