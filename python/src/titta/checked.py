"""Objects whose settings can be assigned, but not misspelled."""
import difflib


class _Type(type):
    def __call__(cls, *args, **settings):
        out = super().__call__(*args, **settings)
        object.__setattr__(out, '_is_made', True)
        return out


class Checked(metaclass=_Type):
    """Base class. Assigning to a setting that does not exist is an error once an object is made.

    That does not apply to classes that users base on those of Titta, as these can have attributes of their own.
    """

    _is_made = False

    def __setattr__(self, name, value):
        if self._is_made and not name.startswith('_') and type(self).__module__.startswith('titta.') and not hasattr(self, name):
            known = [k for k in dir(self) if not k.startswith('_') and not callable(getattr(self, k))]
            hint = difflib.get_close_matches(name, known, 1)
            raise AttributeError(f'{type(self).__name__} has no setting {name!r}.' + (f' Did you mean {hint[0]!r}?' if hint else ''))
        super().__setattr__(name, value)
