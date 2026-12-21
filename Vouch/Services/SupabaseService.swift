import Foundation
import Supabase

/// The live catalogue. Reads go through RPC functions that return camelCase JSON;
/// a new search goes through the `search` edge function. No sign-in: only the public anon key is used.
final class SupabaseService: VouchService {
    let isDemo = false
    private let client: SupabaseClient

    init(url: URL, anonKey: String) {
        client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
    }

    // MARK: Helpers

    private func rpc<T: Decodable>(_ fn: String, _ params: some Encodable & Sendable) async throws -> T {
        let response = try await client.rpc(fn, params: params).execute()
        return try JSON.decoder.decode(T.self, from: response.data)
    }

    private func rpc<T: Decodable>(_ fn: String) async throws -> T {
        let response = try await client.rpc(fn).execute()
        return try JSON.decoder.decode(T.self, from: response.data)
    }

    /// Turns an edge function error body `{ "message": "…" }` into a readable error.
    private func readable(_ error: Error) -> Error {
        if case let FunctionsError.httpError(_, data) = error {
            struct Body: Decodable { let message: String? }
            if let body = try? JSONDecoder().decode(Body.self, from: data), let message = body.message {
                return VouchError(message: message)
            }
        }
        if (error as? URLError) != nil {
            return VouchError(message: "You seem to be offline. Check your connection and try again.")
        }
        return error
    }


    // MARK: Catalogue

    private struct CategoryParams: Encodable, Sendable { let p_category: String }
    private struct QueryParams: Encodable, Sendable { let p_query: String }
    private struct IdParams: Encodable, Sendable { let p_id: String }

    func categories() async throws -> [ProductCategory] { try await rpc("list_categories") }

    func stores() async throws -> [Store] { try await rpc("list_stores") }

    func categoryProducts(_ slug: String) async throws -> [ProductSummary] {
        try await rpc("category_products", CategoryParams(p_category: slug))
    }

    func suggestions(_ query: String) async throws -> [ProductSummary] {
        try await rpc("search_products", QueryParams(p_query: query))
    }

    private struct FindBody: Encodable, Sendable { let query: String }
    private struct PhotoBody: Encodable, Sendable { let photoFor: String }

    func find(_ query: String) async throws -> FindResult {
        do {
            return try await client.functions.invoke("find-products", options: FunctionInvokeOptions(body: FindBody(query: query)), decoder: JSON.decoder)
        } catch {
            throw readable(error)
        }
    }

    func upgradePhoto(_ id: String) async -> ProductSummary? {
        let result: PhotoUpgrade? = try? await client.functions.invoke(
            "find-products", options: FunctionInvokeOptions(body: PhotoBody(photoFor: id)), decoder: JSON.decoder)
        return result?.updated == true ? result?.product : nil
    }

    private struct ReviewsBody: Encodable, Sendable { let productId: String }

    func webReviews(_ id: String) async -> WebReviews {
        do {
            return try await client.functions.invoke(
                "review-summary", options: FunctionInvokeOptions(body: ReviewsBody(productId: id)), decoder: JSON.decoder)
        } catch {
            return WebReviews(status: .unavailable)
        }
    }

    func refreshComments(_ id: String) async -> CommentsRefresh? {
        try? await client.functions.invoke(
            "product-comments", options: FunctionInvokeOptions(body: ReviewsBody(productId: id)), decoder: JSON.decoder)
    }

    private struct LookupBody: Encodable, Sendable {
        var query: String?
        var url: String?
    }

    func lookup(_ request: LookupRequest) async throws -> LookupResult {
        let body: LookupBody = switch request {
        case .query(let q): LookupBody(query: q)
        case .link(let u): LookupBody(url: u.absoluteString)
        }
        do {
            return try await client.functions.invoke("search", options: FunctionInvokeOptions(body: body), decoder: JSON.decoder)
        } catch {
            throw readable(error)
        }
    }

    func productPage(_ id: String) async throws -> ProductPage {
        let response = try await client.rpc("product_page", params: IdParams(p_id: id)).execute()
        if String(data: response.data, encoding: .utf8) == "null" { throw VouchError.notFound }
        return try JSON.decoder.decode(ProductPage.self, from: response.data)
    }

    private struct SimilarParams: Encodable, Sendable {
        let p_id: String
        let p_viewer: String?
    }

    private struct ViewParams: Encodable, Sendable {
        let p_id: String
        let p_viewer: String
    }

    func similar(to product: ProductSummary, viewer: String?) async -> SimilarProducts {
        let found: SimilarProducts? = try? await rpc("similar_products", SimilarParams(p_id: product.id, p_viewer: viewer))
        return found ?? .empty
    }

    func logView(_ id: String, viewer: String) async {
        _ = try? await client.rpc("log_product_view", params: ViewParams(p_id: id, p_viewer: viewer)).execute()
    }
}
