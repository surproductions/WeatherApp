# Temporary: rewrites the Places list in one of several ways, to find which keeps the rows right on iOS 18.
import sys
p, v = 'ios/LittleWeather/Views/PlacesView.swift', sys.argv[1]
s = open(p).read()
def sub(a, b):
    global s
    assert s.count(a) == 1, (v, a, s.count(a))
    s = s.replace(a, b)
button = 'Button("Remove", systemImage: "trash", role: .destructive) { withAnimation { store.remove(place) } }'
if v in ('norole', 'plain'): sub(button, 'Button("Remove", systemImage: "trash") { ' + ('withAnimation { store.remove(place) }' if v == 'norole' else 'store.remove(place)') + ' }.tint(.red)')
if v == 'noanimation': sub(button, button.replace('withAnimation { store.remove(place) }', 'store.remove(place)'))
if v == 'sections':
    sub('                ForEach(store.places) { place in\n', '                Section { ForEach(store.places) { place in\n')
    sub('                        }\n                }\n            }\n            .listStyle', '                        }\n                } }\n            }\n            .listStyle')
if v == 'nonotice': sub('if store.caveat(for: store.places) != nil {', 'if false {')
if v == 'notimeline': sub('TimelineView(.everyMinute) { _ in card }', 'card')
open(p, 'w').write(s)
