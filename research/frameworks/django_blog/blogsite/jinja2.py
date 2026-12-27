"""Jinja2 environment for the optional Jinja2 template backend (DJANGO_TEMPLATES=jinja2), as Django's docs set it up."""
from django.template.defaultfilters import linebreaks_filter
from django.templatetags.static import static
from django.urls import reverse
from jinja2 import Environment


def environment(**options):
    env = Environment(**options)
    env.globals.update({"static": static, "url": reverse})
    env.filters["linebreaks"] = linebreaks_filter
    return env
