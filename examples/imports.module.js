// Parse or print this Module with the native CLI; module loading is a later phase.
import './setup.js';
import settings from './settings.json' with { type: 'json' };
import * as paths from './paths.js';
import loader, { readFile as read, 'text/plain' as textKind } from './loader.js';
import {} from './empty.js';
import './empty-attributes.js' with {};

const input = paths.resolve(settings.input);
const contents = read(input, textKind);
loader(contents);
