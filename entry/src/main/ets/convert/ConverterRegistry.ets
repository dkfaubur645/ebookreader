import { Converter } from './Converter';
import { TxtConverter } from './TxtConverter';

export class ConverterRegistry {
  private static shared: ConverterRegistry = new ConverterRegistry();
  private converters: Map<string, Converter> = new Map<string, Converter>();
  private initialized: boolean = false;

  static get(): ConverterRegistry {
    const registry = ConverterRegistry.shared;
    if (!registry.initialized) {
      registry.register(new TxtConverter());
      registry.initialized = true;
    }
    return registry;
  }

  register(converter: Converter): void {
    this.converters.set(converter.id, converter);
  }

  get(id: string): Converter | undefined {
    return this.converters.get(id);
  }

  list(): Converter[] {
    const result: Converter[] = [];
    this.converters.forEach((converter: Converter) => {
      result.push(converter);
    });
    return result;
  }

  txt(): Converter {
    return this.converters.get('txt') as Converter;
  }
}
